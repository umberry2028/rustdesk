import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path_provider/path_provider.dart';

import '../models/platform_model.dart';
import 'lp_api.dart';

/// LP Remote：设备资料采集与封面缓存。
/// - Windows 被控端启动后上报硬件信息（主板/CPU/网卡/内存/系统/显卡）与当前桌面壁纸封面；
/// - 任意端通过 [LpCoverCache] 按设备 ID 拉取并缓存封面图。

const String _kPsSysinfoScript = r'''
[Console]::OutputEncoding=[Text.Encoding]::UTF8
$ErrorActionPreference='SilentlyContinue'
$mb=Get-CimInstance Win32_BaseBoard | Select-Object -First 1
$cpu=Get-CimInstance Win32_Processor | Select-Object -First 1
$nic=Get-CimInstance Win32_NetworkAdapterConfiguration | Where-Object {$_.IPEnabled -and $_.MACAddress} | Select-Object -First 1
$cs=Get-CimInstance Win32_ComputerSystem | Select-Object -First 1
$os=Get-CimInstance Win32_OperatingSystem | Select-Object -First 1
$gpu=@(Get-CimInstance Win32_VideoController | Where-Object {$_.Name} | Select-Object -ExpandProperty Name)
$out=@{
  board=(("{0} {1}" -f $mb.Manufacturer,$mb.Product) -replace '\s+',' ').Trim()
  cpu=(($cpu.Name) -replace '\s+',' ').Trim()
  mac=($nic.MACAddress)
  memory=("{0} MB" -f [int][math]::Round($cs.TotalPhysicalMemory/1MB))
  os=(("{0} {1} {2}" -f $os.Caption,$os.Version,$os.OSArchitecture) -replace '\s+',' ').Trim()
  gpu=($gpu -join ' | ')
}
$out | ConvertTo-Json -Compress
''';

Future<Map<String, String>?> _collectSysinfo() async {
  if (!Platform.isWindows) return null;
  try {
    final res = await Process.run(
      'powershell.exe',
      [
        '-NoProfile',
        '-NonInteractive',
        // -Command takes an inline script and is not subject to the script execution
        // policy, so -ExecutionPolicy Bypass is unnecessary and triggers AV heuristics.
        '-Command',
        _kPsSysinfoScript,
      ],
      stdoutEncoding: null,
      stderrEncoding: null,
    ).timeout(const Duration(seconds: 25));
    final out = utf8
        .decode(res.stdout is List<int> ? res.stdout as List<int> : const [])
        .trim();
    final start = out.indexOf('{');
    final end = out.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    final decoded = json.decode(out.substring(start, end + 1));
    if (decoded is! Map) return null;
    final info = <String, String>{};
    decoded.forEach((k, v) {
      final s = (v ?? '').toString().trim();
      if (s.isNotEmpty && s != 'null') info[k.toString()] = s;
    });
    return info.isEmpty ? null : info;
  } catch (e) {
    debugPrint('lp collect sysinfo: $e');
    return null;
  }
}

bool _isImageBytes(List<int> b) {
  if (b.length < 12) return false;
  if (b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return true;
  if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return true;
  if (b[0] == 0x52 &&
      b[1] == 0x49 &&
      b[2] == 0x46 &&
      b[3] == 0x46 &&
      b[8] == 0x57 &&
      b[9] == 0x45) return true;
  return false;
}

/// 读取当前 Windows 桌面壁纸作为设备封面（TranscodedWallpaper 或缓存壁纸中最新的图片）。
Future<Uint8List?> _readWallpaper() async {
  if (!Platform.isWindows) return null;
  final appData = Platform.environment['APPDATA'];
  if (appData == null || appData.isEmpty) return null;
  final themeDir = '$appData\\Microsoft\\Windows\\Themes';
  final candidates = <File>[];
  try {
    final tp = File('$themeDir\\TranscodedWallpaper');
    if (await tp.exists()) candidates.add(tp);
  } catch (_) {}
  try {
    final dir = Directory('$themeDir\\CachedFiles');
    if (await dir.exists()) {
      final files = <File>[];
      await for (final e in dir.list()) {
        if (e is File) files.add(e);
      }
      files.sort(
          (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
      candidates.addAll(files.take(3));
    }
  } catch (_) {}
  for (final f in candidates) {
    try {
      final st = await f.stat();
      if (st.size <= 0 || st.size > 5 * 1024 * 1024) continue;
      final bytes = await f.readAsBytes();
      if (_isImageBytes(bytes)) return bytes;
    } catch (_) {}
  }
  return null;
}

Timer? _lpProfileRetryTimer;
int _lpProfileRetryAttempt = 0;
bool _lpProfileRunning = false;

void _scheduleProfileRetry() {
  if (_lpProfileRetryTimer != null) return;
  const delays = [8, 20, 40, 60, 120, 180];
  if (_lpProfileRetryAttempt >= delays.length) return;
  final sec = delays[_lpProfileRetryAttempt];
  _lpProfileRetryAttempt++;
  _lpProfileRetryTimer = Timer(Duration(seconds: sec), () {
    _lpProfileRetryTimer = null;
    lpSyncDeviceProfile();
  });
}

/// 上报本机硬件信息与封面。只在 Windows 被控端运行；失败自动退避重试。
/// 内容未变化时跳过上传（通过本机 option 里的签名判断）。
Future<void> lpSyncDeviceProfile({bool force = false}) async {
  if (!Platform.isWindows) return;
  if (_lpProfileRunning) return;
  _lpProfileRunning = true;
  var ok = true;
  try {
    final myId = (await bind.mainGetMyId()).trim();
    if (myId.isEmpty) {
      ok = false;
    } else {
      final uuid = await bind.mainGetUuid();
      final info = await _collectSysinfo();
      if (info != null && info.isNotEmpty) {
        final sig = md5.convert(utf8.encode(jsonEncode(info))).toString();
        final old = force ? '' : bind.mainGetLocalOption(key: 'lp_sysinfo_sig');
        if (old != sig) {
          final up = await lpUploadSysinfo(myId, uuid, info);
          if (up) {
            bind.mainSetLocalOption(key: 'lp_sysinfo_sig', value: sig);
          } else {
            ok = false;
          }
        }
      }
      final cover = await _readWallpaper();
      if (cover != null && cover.isNotEmpty) {
        final sig = '${md5.convert(cover)}:${cover.length}';
        final old = force ? '' : bind.mainGetLocalOption(key: 'lp_cover_sig');
        if (old != sig) {
          final up = await lpUploadCover(myId, uuid, cover);
          if (up) {
            bind.mainSetLocalOption(key: 'lp_cover_sig', value: sig);
          } else {
            ok = false;
          }
        }
      }
    }
  } catch (e) {
    debugPrint('lp sync device profile: $e');
    ok = false;
  } finally {
    _lpProfileRunning = false;
  }
  if (!ok) {
    _scheduleProfileRetry();
  } else {
    _lpProfileRetryTimer?.cancel();
    _lpProfileRetryTimer = null;
    _lpProfileRetryAttempt = 0;
  }
}

/// 设备封面图内存 + 本地文件缓存（7 天有效）。
class LpCoverCache {
  LpCoverCache._();

  static final Map<String, Uint8List?> _mem = {};

  static Future<Uint8List?> load(String peerId, {bool refresh = false}) async {
    if (peerId.isEmpty) return null;
    if (!refresh && _mem.containsKey(peerId)) return _mem[peerId];
    try {
      final dir = await getTemporaryDirectory();
      final sep = Platform.pathSeparator;
      final f = File('${dir.path}${sep}lp_covers$sep$peerId.img');
      if (!refresh && await f.exists()) {
        final st = await f.stat();
        if (DateTime.now().difference(st.modified) < const Duration(days: 7)) {
          final b = await f.readAsBytes();
          if (b.isNotEmpty) {
            _mem[peerId] = b;
            return b;
          }
        }
      }
      final b = await lpFetchPeerCover(peerId);
      if (b != null && b.isNotEmpty) {
        _mem[peerId] = b;
        try {
          await f.parent.create(recursive: true);
          await f.writeAsBytes(b, flush: false);
        } catch (_) {}
        return b;
      }
      // 没有封面或网络失败：本轮运行内不再重复请求，下次启动再试
      _mem[peerId] = null;
      return null;
    } catch (_) {
      _mem[peerId] = null;
      return null;
    }
  }

  static void invalidate(String peerId) {
    _mem.remove(peerId);
  }
}

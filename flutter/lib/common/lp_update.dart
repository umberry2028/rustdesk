import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// 栖联 LS Link 客户端更新版本号：每次发布新包时 +1，并与服务器 /dl/latest.json 的 build 比较。
const int kLpUpdateBuild = 18;

/// 服务器上的更新清单（由发布脚本/人工维护）。
const String kLpUpdateManifestUrl = 'https://dl.vectinfo.cn/dl/latest.json';

const String _kLpSkipUpdateBuild = 'lp_skip_update_build';
const String _kLpUpdateChannel = 'mChannel';

class LpUpdateInfo {
  final String version;
  final int build;
  final String notes;
  final String url;
  final int size;
  final String md5;

  LpUpdateInfo({
    required this.version,
    required this.build,
    required this.notes,
    required this.url,
    required this.size,
    required this.md5,
  });
}

/// 启动后自动检查更新（Windows / Android / iOS，静默失败；每隔 6 小时再查一次）。
void lpCheckUpdateOnStart() {
  if (isWeb || (!isWindows && !isAndroid && !isIOS)) return;
  Timer(const Duration(seconds: 6), () => lpCheckUpdate(silent: true));
  Timer.periodic(const Duration(hours: 6), (_) => lpCheckUpdate(silent: true));
}

Future<LpUpdateInfo?> lpFetchUpdateInfo() async {
  try {
    final resp = await http
        .get(Uri.parse(
            '$kLpUpdateManifestUrl?t=${DateTime.now().millisecondsSinceEpoch}'))
        .timeout(const Duration(seconds: 12));
    if (resp.statusCode != 200) return null;
    final data = jsonDecode(utf8.decode(resp.bodyBytes));
    if (data is! Map<String, dynamic>) return null;
    final rawBuild = data['build'];
    final build = rawBuild is int
        ? rawBuild
        : int.tryParse('${rawBuild ?? ''}') ?? 0;
    final platformKey = isAndroid
        ? 'android'
        : (isIOS ? 'ios' : (isWindows ? 'windows' : ''));
    if (platformKey.isEmpty) return null;
    final p = data[platformKey];
    if (p is! Map<String, dynamic>) return null;
    final url = '${p['url'] ?? ''}';
    if (url.isEmpty) return null;
    final rawSize = p['size'];
    final size = rawSize is int ? rawSize : int.tryParse('${rawSize ?? ''}') ?? 0;
    return LpUpdateInfo(
      version: '${data['version'] ?? ''}',
      build: build,
      notes: '${data['notes'] ?? ''}',
      url: url,
      size: size,
      md5: '${p['md5'] ?? ''}',
    );
  } catch (e) {
    debugPrint('LP update fetch failed: $e');
    return null;
  }
}

/// [silent] 为 true 时只在新版本可用且用户未跳过该版本时弹窗。
Future<void> lpCheckUpdate({bool silent = false}) async {
  if (isWeb || (!isWindows && !isAndroid && !isIOS)) {
    if (!silent) showToast('当前平台暂不支持应用内更新');
    return;
  }
  final info = await lpFetchUpdateInfo();
  if (info == null) {
    if (!silent) showToast('检查更新失败，请检查网络');
    return;
  }
  if (info.build <= kLpUpdateBuild) {
    if (!silent) showToast('已是最新版本');
    return;
  }
  if (silent) {
    final skipped = bind.mainGetLocalOption(key: _kLpSkipUpdateBuild);
    if (skipped == '${info.build}') return;
  }
  _lpShowUpdateDialog(info);
}

void _lpShowUpdateDialog(LpUpdateInfo info) {
  final sizeText = info.size > 0
      ? '，安装包 ${(info.size / 1024 / 1024).toStringAsFixed(1)} MB'
      : '';
  gFFI.dialogManager.show((setState, close, context) {
    return CustomAlertDialog(
      title: Text('发现新版本 ${info.version}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('当前更新号 $kLpUpdateBuild，新版本更新号 ${info.build}$sizeText',
              style: const TextStyle(fontSize: 13)),
          if (info.notes.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(info.notes.trim(),
                style: const TextStyle(fontSize: 13, height: 1.5)),
          ],
          const SizedBox(height: 10),
          Text(
            isAndroid
                ? '点击“立即更新”将在浏览器打开下载页面，下载完成后按提示安装。'
                : (isIOS
                    ? '点击“立即更新”将打开下载页面；iOS 安装包未签名，需要用 AltStore / Sideloadly 重新签名安装。'
                    : '点击“立即更新”将下载安装程序并自动安装、重启（会弹出管理员权限确认）。'),
            style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor),
          ),
        ],
      ),
      actions: [
        dialogButton('稍后', onPressed: () {
          bind.mainSetLocalOption(
              key: _kLpSkipUpdateBuild, value: '${info.build}');
          close();
        }, isOutline: true),
        dialogButton('立即更新', onPressed: () {
          close();
          _lpStartUpdate(info);
        }),
      ],
    );
  }, tag: 'lp-update-available');
}

void _lpStartUpdate(LpUpdateInfo info) {
  if (isAndroid) {
    // Android 主控版不再申请“安装未知应用”权限，改为在浏览器中下载安装包手动安装。
    launchUrl(Uri.parse(info.url), mode: LaunchMode.externalApplication);
    showToast('已打开下载页面，请下载后按提示安装');
    return;
  }
  gFFI.dialogManager.show((setState, close, context) {
    return CustomAlertDialog(
      title: Text('更新到 ${info.version}'),
      content: _LpUpdateProgressDialog(
        info: info,
        onClose: () => close(),
      ),
    );
  }, tag: 'lp-update-progress');
}

Future<String> _lpMd5OfFile(File file) async {
  final digest = await md5.bind(file.openRead()).first;
  return digest.toString();
}

Future<File> _lpDownloadUpdate(
    LpUpdateInfo info, void Function(int received, int total) onProgress) async {
  final dir = await getTemporaryDirectory();
  final ext = isAndroid ? 'apk' : 'exe';
  final file =
      File('${dir.path}${Platform.pathSeparator}lp_remote_update_${info.build}.$ext');
  if (await file.exists() &&
      info.size > 0 &&
      await file.length() == info.size &&
      info.md5.isNotEmpty) {
    if (await _lpMd5OfFile(file) == info.md5) {
      onProgress(info.size, info.size);
      return file;
    }
  }
  if (await file.exists()) await file.delete();
  final client = http.Client();
  try {
    final resp = await client
        .send(http.Request('GET', Uri.parse(info.url)))
        .timeout(const Duration(seconds: 30));
    if (resp.statusCode != 200) {
      throw '下载失败（HTTP ${resp.statusCode}）';
    }
    final total = info.size > 0 ? info.size : (resp.contentLength ?? 0);
    final sink = file.openWrite();
    int received = 0;
    try {
      await for (final chunk in resp.stream) {
        sink.add(chunk);
        received += chunk.length;
        onProgress(received, total);
      }
    } finally {
      await sink.close();
    }
  } finally {
    client.close();
  }
  if (info.size > 0 && await file.length() != info.size) {
    await file.delete();
    throw '安装包大小校验失败';
  }
  if (info.md5.isNotEmpty) {
    if (await _lpMd5OfFile(file) != info.md5) {
      await file.delete();
      throw '安装包校验失败（md5 不一致）';
    }
  }
  return file;
}

class _LpUpdateProgressDialog extends StatefulWidget {
  final LpUpdateInfo info;
  final VoidCallback onClose;

  const _LpUpdateProgressDialog(
      {Key? key, required this.info, required this.onClose})
      : super(key: key);

  @override
  State<_LpUpdateProgressDialog> createState() =>
      _LpUpdateProgressDialogState();
}

class _LpUpdateProgressDialogState extends State<_LpUpdateProgressDialog> {
  double _progress = 0;
  String _status = '准备下载安装包...';
  String? _error;
  bool _busy = true;
  bool _indeterminate = true;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    try {
      final file = await _lpDownloadUpdate(widget.info, (received, total) {
        if (!mounted) return;
        setState(() {
          _indeterminate = total <= 0;
          _progress =
              total > 0 ? (received / total).clamp(0.0, 1.0).toDouble() : 0;
          _status = total > 0
              ? '正在下载 ${(received / 1024 / 1024).toStringAsFixed(1)} / ${(total / 1024 / 1024).toStringAsFixed(1)} MB'
              : '正在下载 ${(received / 1024 / 1024).toStringAsFixed(1)} MB';
        });
      });
      if (!mounted) return;
      if (isWindows) {
        if (!bind.mainIsInstalled()) {
          await launchUrl(Uri.parse(widget.info.url));
          if (!mounted) return;
          setState(() {
            _busy = false;
            _indeterminate = false;
            _status = '当前为便携运行，已打开下载页面';
          });
          return;
        }
        setState(() {
          _indeterminate = false;
          _progress = 1;
          _status = '下载完成，正在启动安装程序（如出现管理员确认请点“是”）...';
        });
        // 安装程序是静默模式，会先结束本进程再覆盖安装，不会自己重新打开界面；
        // 所以先起一个独立的隐藏脚本：等安装进程出现并退出后重新启动新版程序。
        // 用 wscript 以隐藏方式运行批处理，避免弹出黑色 cmd 窗口。
        final exePath = Platform.resolvedExecutable;
        final setupName = file.uri.pathSegments.last;
        final bat = File(
            '${file.parent.path}${Platform.pathSeparator}lp_update_relaunch.bat');
        await bat.writeAsString('@echo off\r\n'
            'set /a n=0\r\n'
            ':waitappear\r\n'
            'tasklist /FI "IMAGENAME eq $setupName" | find /I "$setupName" >nul\r\n'
            'if not errorlevel 1 goto waitgone\r\n'
            'set /a n+=1\r\n'
            'if %n% GEQ 90 goto launch\r\n'
            'ping -n 2 127.0.0.1 >nul\r\n'
            'goto waitappear\r\n'
            ':waitgone\r\n'
            'ping -n 3 127.0.0.1 >nul\r\n'
            'tasklist /FI "IMAGENAME eq $setupName" | find /I "$setupName" >nul\r\n'
            'if not errorlevel 1 goto waitgone\r\n'
            ':launch\r\n'
            'start "" "$exePath"\r\n');
        final vbs = File(
            '${file.parent.path}${Platform.pathSeparator}lp_update_relaunch.vbs');
        final batEsc = bat.path.replaceAll('"', '""');
        await vbs.writeAsString('Set sh = CreateObject("WScript.Shell")\r\n'
            'sh.Run "cmd /c ""$batEsc""", 0, False\r\n');
        await Process.start('wscript.exe', ['//B', '//Nologo', vbs.path],
            mode: ProcessStartMode.detached);
        setState(() {
          _status = '正在安装，请在弹出的管理员确认中点“是”...';
        });
        final proc = await Process.start(file.path,
            ['/VERYSILENT', '/CLOSEAPPLICATIONS', '/NORESTART', '/SUPPRESSMSGBOXES']);
        final code = await proc.exitCode;
        // 安装成功时本进程会被安装程序结束，不会执行到这里。
        if (!mounted) return;
        setState(() {
          _busy = false;
          _status = '安装未完成';
          _error =
              '安装程序已退出（退出码 $code），可能取消了管理员确认。可再次点击“立即更新”。';
        });
      } else if (isAndroid) {
        setState(() {
          _indeterminate = false;
          _progress = 1;
          _status = '下载完成，正在打开安装界面...';
        });
        const channel = MethodChannel(_kLpUpdateChannel);
        final ok = await channel.invokeMethod('installApk', {'path': file.path});
        if (!mounted) return;
        setState(() {
          _busy = false;
          _status = ok == true
              ? '已打开系统安装界面，请按提示完成安装'
              : '需要先允许“安装未知应用”，已打开设置页；授权后请再次点击“立即更新”';
        });
      } else if (isIOS) {
        setState(() {
          _busy = false;
          _indeterminate = false;
          _progress = 1;
          _status = '已打开下载页面；请下载后用 AltStore / Sideloadly 重新签名安装';
        });
        await launchUrl(Uri.parse(widget.info.url));
      } else {
        setState(() {
          _busy = false;
          _status = '当前平台暂不支持应用内安装，已打开下载页面';
        });
        await launchUrl(Uri.parse(widget.info.url));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _indeterminate = false;
        _status = '更新失败';
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_status, style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 12),
        LinearProgressIndicator(value: _indeterminate ? null : _progress),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!,
              style: const TextStyle(fontSize: 12, color: Colors.redAccent)),
        ],
        if (!_busy) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton(
              onPressed: widget.onClose,
              child: const Text('关闭'),
            ),
          ),
        ],
      ],
    );
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_hbb/models/platform_model.dart';
import 'package:http/http.dart' as http;

/// LP Remote：旧版统一永久密码（仅作老设备兼容兜底）。
const String kLpLegacyPassword = 'Lp202612';

Future<String> _lpApiBase() async {
  final base = await bind.mainGetApiServer();
  return base.endsWith('/') ? base.substring(0, base.length - 1) : base;
}

Map<String, String> _authHeaders([String? token]) {
  final t = token ?? bind.mainGetLocalOption(key: 'access_token');
  final headers = <String, String>{'Content-Type': 'application/json'};
  if (t.isNotEmpty) {
    headers['Authorization'] = 'Bearer $t';
  }
  return headers;
}

/// 从服务端获取某台设备的独立访问密码（仅账号名下设备可查）。
/// 失败返回空字符串，由调用方决定是否回退旧密码。
Future<String> lpFetchPeerPassword(String id) async {
  try {
    final base = await _lpApiBase();
    final uri = Uri.parse('$base/lp/peer/password?id=${Uri.encodeQueryComponent(id)}');
    final resp = await http
        .get(uri, headers: _authHeaders())
        .timeout(const Duration(seconds: 4));
    if (resp.statusCode != 200) return '';
    final data = json.decode(utf8.decode(resp.bodyBytes));
    if (data is Map && data['password'] is String) {
      return data['password'] as String;
    }
  } catch (_) {}
  return '';
}

/// 从服务端获取账号名下所有设备的备注名（id -> alias），实现多设备备注同步。
/// 请求失败返回 null（调用方保留旧数据），成功但没有备注返回空 Map。
Future<Map<String, String>?> lpFetchPeerAliases() async {
  try {
    final base = await _lpApiBase();
    final resp = await http
        .get(Uri.parse('$base/lp/peer/aliases'), headers: _authHeaders())
        .timeout(const Duration(seconds: 4));
    if (resp.statusCode != 200) return null;
    final data = json.decode(utf8.decode(resp.bodyBytes));
    if (data is Map && data['aliases'] is Map) {
      final out = <String, String>{};
      (data['aliases'] as Map).forEach((k, v) {
        if (k is String && v is String && v.isNotEmpty) out[k] = v;
      });
      return out;
    }
  } catch (_) {}
  return null;
}

String lpGenerateDevicePassword() {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';
  final rnd = Random.secure();
  return List.generate(14, (_) => chars[rnd.nextInt(chars.length)]).join();
}

bool _lpPasswordChecked = false;
Timer? _lpPasswordRetryTimer;
int _lpPasswordRetryAttempt = 0;

/// 上传失败（例如刚安装时服务端还没登记设备、网络未就绪）时按退避自动重试，
/// 避免必须重启客户端才会重新登记密码。
void _lpSchedulePasswordRetry() {
  if (_lpPasswordRetryTimer != null) return;
  const delays = [3, 6, 10, 15, 20, 30, 30, 60, 60, 60, 120, 120];
  if (_lpPasswordRetryAttempt >= delays.length) return;
  final seconds = delays[_lpPasswordRetryAttempt];
  _lpPasswordRetryAttempt++;
  _lpPasswordRetryTimer = Timer(Duration(seconds: seconds), () {
    _lpPasswordRetryTimer = null;
    lpEnsureDevicePassword();
  });
}

/// 每台设备首次运行时把统一密码替换成独立随机密码，并登记到服务端。
/// 之后所有登录同一账号的设备连接它时都会自动取用这个独立密码。
Future<void> lpEnsureDevicePassword() async {
  if (_lpPasswordChecked) return;
  _lpPasswordChecked = true;
  try {
    final myId = await bind.mainGetMyId();
    if (myId.isEmpty) {
      _lpPasswordChecked = false;
      _lpSchedulePasswordRetry();
      return;
    }
    var pwd = bind.mainGetLocalOption(key: 'lp_device_password');
    if (pwd.isEmpty || pwd == kLpLegacyPassword || pwd.length < 12) {
      final candidate = lpGenerateDevicePassword();
      final ok =
          await bind.mainSetPermanentPasswordWithResult(password: candidate);
      if (!ok) {
        // 服务尚未就绪，稍后自动重试
        _lpPasswordChecked = false;
        _lpSchedulePasswordRetry();
        return;
      }
      bind.mainSetLocalOption(key: 'lp_device_password', value: candidate);
      pwd = candidate;
    }
    final uuid = await bind.mainGetUuid();
    final uploaded = await lpUploadDevicePassword(myId, uuid, pwd);
    if (!uploaded) {
      _lpPasswordChecked = false;
      _lpSchedulePasswordRetry();
    } else {
      _lpPasswordRetryTimer?.cancel();
      _lpPasswordRetryTimer = null;
      _lpPasswordRetryAttempt = 0;
    }
  } catch (_) {
    _lpPasswordChecked = false;
    _lpSchedulePasswordRetry();
  }
}

/// 把本机生成的独立密码登记到服务端，供同账号其他设备自动连接时取用。
Future<bool> lpUploadDevicePassword(
    String id, String uuid, String password) async {
  try {
    final base = await _lpApiBase();
    final resp = await http
        .post(
          Uri.parse('$base/lp/device/password'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({'id': id, 'uuid': uuid, 'password': password}),
        )
        .timeout(const Duration(seconds: 4));
    return resp.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// 上报本机硬件信息（主板/CPU/网卡/内存/系统/显卡），供其他设备在“设备信息”页查看。
Future<bool> lpUploadSysinfo(
    String id, String uuid, Map<String, dynamic> info) async {
  try {
    final base = await _lpApiBase();
    final resp = await http
        .post(
          Uri.parse('$base/lp/device/sysinfo'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({'id': id, 'uuid': uuid, 'info': info}),
        )
        .timeout(const Duration(seconds: 6));
    return resp.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// 获取某台设备的硬件信息。返回 {'info': {...}, 'basic': {...}}，失败返回 null。
Future<Map<String, dynamic>?> lpFetchPeerSysinfo(String id) async {
  try {
    final base = await _lpApiBase();
    final uri =
        Uri.parse('$base/lp/peer/sysinfo?id=${Uri.encodeQueryComponent(id)}');
    final resp =
        await http.get(uri, headers: _authHeaders()).timeout(const Duration(seconds: 6));
    if (resp.statusCode != 200) return null;
    final data = json.decode(utf8.decode(resp.bodyBytes));
    if (data is Map) {
      return {
        'info': data['info'] is Map ? data['info'] : <String, dynamic>{},
        'basic': data['basic'] is Map ? data['basic'] : <String, dynamic>{},
      };
    }
  } catch (_) {}
  return null;
}

/// 上传本机桌面封面图（JPEG/PNG/WebP 原始字节），失败返回 false。
Future<bool> lpUploadCover(String id, String uuid, List<int> bytes) async {
  try {
    final base = await _lpApiBase();
    final resp = await http
        .post(
          Uri.parse('$base/lp/device/cover'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode(
              {'id': id, 'uuid': uuid, 'data': base64Encode(bytes)}),
        )
        .timeout(const Duration(seconds: 30));
    return resp.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// 下载某台设备的封面图；没有封面或失败返回 null。
Future<Uint8List?> lpFetchPeerCover(String id) async {
  try {
    final base = await _lpApiBase();
    final uri =
        Uri.parse('$base/lp/peer/cover?id=${Uri.encodeQueryComponent(id)}');
    final resp = await http
        .get(uri, headers: _authHeaders())
        .timeout(const Duration(seconds: 8));
    if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
      return resp.bodyBytes;
    }
  } catch (_) {}
  return null;
}

/// 从账号设备列表移除某台设备（解除绑定）。
Future<bool> lpRemovePeer(String id) async {
  try {
    final base = await _lpApiBase();
    final resp = await http
        .post(
          Uri.parse('$base/lp/peer/remove'),
          headers: _authHeaders(),
          body: json.encode({'id': id}),
        )
        .timeout(const Duration(seconds: 6));
    return resp.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// 同步设备备注名到服务端（写入 rustdesk-api 的 peers.alias），全账号可见。
Future<bool> lpSyncPeerAlias(String id, String alias) async {
  try {
    final base = await _lpApiBase();
    final resp = await http
        .post(
          Uri.parse('$base/lp/peer/alias'),
          headers: _authHeaders(),
          body: json.encode({'id': id, 'alias': alias}),
        )
        .timeout(const Duration(seconds: 4));
    return resp.statusCode == 200;
  } catch (_) {
    return false;
  }
}

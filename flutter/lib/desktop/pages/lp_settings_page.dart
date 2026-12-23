import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/common/lp_api.dart';
import 'package:flutter_hbb/common/lp_update.dart';
import 'package:flutter_hbb/common/widgets/login.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:get/get.dart';

/// LP Remote 桌面端设置页（重做版）：左侧胶囊导航 + 右侧分组卡片，
/// 不再沿用 RustDesk 的旧式设置布局。
class LpSettingsPage extends StatefulWidget {
  const LpSettingsPage({Key? key}) : super(key: key);

  @override
  State<LpSettingsPage> createState() => _LpSettingsPageState();
}

class _LpSettingsPageState extends State<LpSettingsPage> {
  int _section = 0;
  bool _showPassword = false;

  static const _accent = Color(0xFF2F6BFF);
  static const _sections = <_NavItem>[
    _NavItem('账号', Icons.person_outline_rounded),
    _NavItem('本机设备', Icons.computer_rounded),
    _NavItem('外观', Icons.palette_outlined),
    _NavItem('连接与画质', Icons.hd_outlined),
    _NavItem('安全', Icons.shield_outlined),
    _NavItem('网络', Icons.lan_outlined),
    _NavItem('关于', Icons.info_outline_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? const Color(0xFF0F1216) : const Color(0xFFF4F5F7);
    final surface = dark ? const Color(0xFF171B22) : Colors.white;
    final border = dark ? const Color(0xFF252B35) : const Color(0xFFE7E9EE);
    final text = dark ? const Color(0xFFF3F4F6) : const Color(0xFF111827);
    final sub = dark ? const Color(0xFF98A2B3) : const Color(0xFF6B7280);
    return Scaffold(
      backgroundColor: bg,
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sidebar(dark, text, sub),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(36, 30, 36, 40),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_sections[_section].label,
                          style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: text,
                              letterSpacing: -0.3)),
                      const SizedBox(height: 4),
                      Text(_subtitle(_section),
                          style: TextStyle(fontSize: 13, color: sub)),
                      const SizedBox(height: 22),
                      _body(context, dark, surface, border, text, sub),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _subtitle(int i) {
    switch (i) {
      case 0:
        return 'LP 账号与登录状态';
      case 1:
        return '本机设备代码、访问密码与后台服务';
      case 2:
        return '主题与显示语言';
      case 3:
        return '默认画质、编码与硬件加速';
      case 4:
        return '每台设备独立访问密码';
      case 5:
        return '服务器与连接方式';
      default:
        return '版本信息';
    }
  }

  Widget _sidebar(bool dark, Color text, Color sub) {
    return Container(
      width: 224,
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF14181F) : Colors.white,
        border: Border(
            right: BorderSide(
                color: dark ? const Color(0xFF252B35) : const Color(0xFFE9EBF0))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 26),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: _accent,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(Icons.cast_connected_rounded,
                      color: Colors.white, size: 17),
                ),
                const SizedBox(width: 10),
                Text('LP Remote',
                    style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: text)),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (var i = 0; i < _sections.length; i++)
                  _navTile(i, _sections[i], dark, text, sub),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Text('LP Remote 2.0',
                style: TextStyle(fontSize: 11.5, color: sub.withOpacity(0.8))),
          ),
        ],
      ),
    );
  }

  Widget _navTile(int i, _NavItem item, bool dark, Color text, Color sub) {
    final selected = _section == i;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _section = i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? _accent.withOpacity(dark ? 0.18 : 0.09) : null,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(item.icon,
                    size: 19, color: selected ? _accent : sub),
                const SizedBox(width: 10),
                Text(item.label,
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w500,
                        color: selected ? _accent : text)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, bool dark, Color surface, Color border,
      Color text, Color sub) {
    switch (_section) {
      case 0:
        return _accountSection(context, dark, surface, border, text, sub);
      case 1:
        return _deviceSection(context, dark, surface, border, text, sub);
      case 2:
        return _appearanceSection(context, dark, surface, border, text, sub);
      case 3:
        return _qualitySection(context, dark, surface, border, text, sub);
      case 4:
        return _securitySection(context, dark, surface, border, text, sub);
      case 5:
        return _networkSection(context, dark, surface, border, text, sub);
      default:
        return _aboutSection(context, dark, surface, border, text, sub);
    }
  }

  // ---------------- 账号 ----------------
  Widget _accountSection(BuildContext context, bool dark, Color surface,
      Color border, Color text, Color sub) {
    return Obx(() {
      final login = gFFI.userModel.isLogin;
      if (!login) {
        return _card(
          surface,
          border,
          child: Column(
            children: [
              const SizedBox(height: 8),
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: _accent.withOpacity(0.10),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.person_outline_rounded,
                    size: 32, color: _accent),
              ),
              const SizedBox(height: 14),
              Text('尚未登录',
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w600, color: text)),
              const SizedBox(height: 6),
              Text('登录后自动列出名下所有设备，点一下即可连接。',
                  style: TextStyle(fontSize: 13, color: sub)),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () => loginDialog(),
                style: FilledButton.styleFrom(
                  backgroundColor: _accent,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 28, vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('登录账号'),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      }
      final name = gFFI.userModel.displayNameOrUserName;
      final userName = gFFI.userModel.userName.value;
      return _card(
        surface,
        border,
        child: Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: _accent.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w700, color: _accent),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: text)),
                  const SizedBox(height: 3),
                  Text(userName.isEmpty ? '' : '@$userName',
                      style: TextStyle(fontSize: 13, color: sub)),
                ],
              ),
            ),
            OutlinedButton(
              onPressed: () async {
                await gFFI.userModel.logOut();
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: text,
                side: BorderSide(color: border),
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('退出登录'),
            ),
          ],
        ),
      );
    });
  }

  // ---------------- 本机设备 ----------------
  Widget _deviceSection(BuildContext context, bool dark, Color surface,
      Color border, Color text, Color sub) {
    return FutureBuilder<Map<String, String>>(
      future: () async {
        final id = await bind.mainGetMyId();
        final pwd = bind.mainGetLocalOption(key: 'lp_device_password');
        final version = await bind.mainGetVersion();
        return {'id': id, 'pwd': pwd, 'version': version};
      }(),
      builder: (context, snap) {
        final data = snap.data ?? {};
        final id = data['id'] ?? '';
        final pwd = data['pwd'] ?? '';
        return Column(
          children: [
            _card(
              surface,
              border,
              child: Column(
                children: [
                  _infoRow(
                    text,
                    sub,
                    '设备代码',
                    formatID(id.isEmpty ? '-' : id),
                    trailing: _copyBtn(context, id, '设备代码已复制'),
                  ),
                  _divider(border),
                  _infoRow(
                    text,
                    sub,
                    '访问密码',
                    pwd.isEmpty
                        ? '启动后自动生成'
                        : (_showPassword ? pwd : '••••••••••••'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (pwd.isNotEmpty)
                          IconButton(
                            tooltip: _showPassword ? '隐藏' : '显示',
                            icon: Icon(
                                _showPassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                size: 18,
                                color: sub),
                            onPressed: () => setState(
                                () => _showPassword = !_showPassword),
                          ),
                        if (pwd.isNotEmpty)
                          _copyBtn(context, pwd, '访问密码已复制'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _card(
              surface,
              border,
              child: _serviceRow(dark, text, sub),
            ),
          ],
        );
      },
    );
  }

  Widget _serviceRow(bool dark, Color text, Color sub) {
    if (!Get.isRegistered<RxBool>(tag: 'stop-service')) {
      return _infoRow(text, sub, '后台服务', '运行中');
    }
    final serviceStop = Get.find<RxBool>(tag: 'stop-service');
    final busy = false.obs;
    return Obx(() => Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: serviceStop.value
                    ? const Color(0xFFF59E0B)
                    : const Color(0xFF22C55E),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('后台服务',
                      style: TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w600, color: text)),
                  const SizedBox(height: 2),
                  Text(serviceStop.value ? '已停止，本机暂时无法被控' : '运行中，本机可被账号内设备控制',
                      style: TextStyle(fontSize: 12, color: sub)),
                ],
              ),
            ),
            OutlinedButton(
              onPressed: busy.value
                  ? null
                  : () async {
                      busy.value = true;
                      await start_service(serviceStop.value);
                      Future.delayed(const Duration(seconds: 1), () {
                        busy.value = false;
                      });
                    },
              style: OutlinedButton.styleFrom(
                foregroundColor: serviceStop.value ? _accent : text,
                side: BorderSide(color: borderOf(context)),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9)),
              ),
              child: Text(serviceStop.value ? '启动服务' : '停止服务'),
            ),
          ],
        ));
  }

  Color borderOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF2A313C)
          : const Color(0xFFE2E5EB);

  // ---------------- 外观 ----------------
  Widget _appearanceSection(BuildContext context, bool dark, Color surface,
      Color border, Color text, Color sub) {
    final current = MyTheme.getThemeModePreference().toShortString();
    final isOptFixed = isOptionFixed(kCommConfKeyTheme);
    return Column(
      children: [
        _card(
          surface,
          border,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label(text, '主题'),
              const SizedBox(height: 10),
              _segmented<String>(
                dark: dark,
                value: current,
                options: const {
                  'light': '浅色',
                  'dark': '深色',
                  'system': '跟随系统',
                },
                onChanged: isOptFixed
                    ? null
                    : (v) async {
                        await MyTheme.changeDarkMode(
                            MyTheme.themeModeFromString(v));
                        if (mounted) setState(() {});
                      },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _card(
          surface,
          border,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label(text, '语言'),
              const SizedBox(height: 10),
              FutureBuilder<String>(
                future: bind.mainGetLangs(),
                builder: (context, snap) {
                  if (!snap.hasData) {
                    return const SizedBox(
                        height: 40,
                        child: Center(
                            child: SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))));
                  }
                  Map<String, String> langsMap = {};
                  try {
                    final list = jsonDecode(snap.data!) as List;
                    for (final v in list) {
                      langsMap[v[0].toString()] = v[1].toString();
                    }
                  } catch (_) {}
                  final keys = <String>[defaultOptionLang, ...langsMap.keys];
                  final values = <String>[
                    '默认（简体中文）',
                    ...langsMap.values
                  ];
                  var currentKey =
                      bind.mainGetLocalOption(key: kCommConfKeyLang);
                  if (!keys.contains(currentKey)) currentKey = defaultOptionLang;
                  return ComboBox(
                    keys: keys,
                    values: values,
                    initialKey: currentKey,
                    enabled: !isOptionFixed(kCommConfKeyLang),
                    onChanged: (key) async {
                      await bind.mainSetLocalOption(
                          key: kCommConfKeyLang, value: key);
                      if (!isWeb) reloadAllWindows();
                      if (!isWeb) bind.mainChangeLanguage(lang: key);
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------- 连接与画质 ----------------
  Widget _qualitySection(BuildContext context, bool dark, Color surface,
      Color border, Color text, Color sub) {
    final qualityRaw = bind.mainGetUserDefaultOption(key: kOptionImageQuality);
    final quality =
        qualityRaw.isEmpty ? kRemoteImageQualityBest : qualityRaw;
    final codec = bind.mainGetUserDefaultOption(key: kOptionCodecPreference);
    final codecOptions = <String, String>{
      'auto': '自动',
      'vp8': 'VP8',
      'vp9': 'VP9',
      'av1': 'AV1',
    };
    try {
      final m = jsonDecode(bind.mainSupportedHwdecodings()) as Map;
      if (m['h264'] == true) codecOptions['h264'] = 'H.264 硬解';
      if (m['h265'] == true) codecOptions['h265'] = 'H.265 硬解';
    } catch (_) {}
    return Column(
      children: [
        _card(
          surface,
          border,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label(text, '默认画质'),
              const SizedBox(height: 4),
              Text('“高清”更清晰但占用带宽更高；“流畅”延迟更低，适合手机流量。',
                  style: TextStyle(fontSize: 12, color: sub)),
              const SizedBox(height: 10),
              _segmented<String>(
                dark: dark,
                value: quality,
                options: const {
                  kRemoteImageQualityBest: '高清',
                  kRemoteImageQualityBalanced: '均衡',
                  kRemoteImageQualityLow: '流畅',
                },
                onChanged: (v) async {
                  await bind.mainSetUserDefaultOption(
                      key: kOptionImageQuality, value: v);
                  if (mounted) setState(() {});
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _card(
          surface,
          border,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label(text, '编码格式'),
              const SizedBox(height: 10),
              _segmented<String>(
                dark: dark,
                value: codecOptions.containsKey(codec) ? codec : 'auto',
                options: codecOptions,
                onChanged: (v) async {
                  await bind.mainSetUserDefaultOption(
                      key: kOptionCodecPreference, value: v);
                  if (mounted) setState(() {});
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _card(
          surface,
          border,
          child: Column(
            children: [
              _switchRow(
                text,
                sub,
                '硬件编解码',
                '使用显卡编解码，降低 CPU 占用（部分机器可能出现花屏时请关闭）',
                isServer: false,
                optionKey: kOptionEnableHwcodec,
                update: (v) {
                  if (v) bind.mainCheckHwcodec();
                },
              ),
              _divider(border),
              _switchRow(
                text,
                sub,
                '自适应码率',
                '根据网络情况自动调整画质与码率',
                isServer: true,
                optionKey: kOptionEnableAbr,
              ),
              _divider(border),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('自动匹配远程分辨率',
                              style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                  color: text)),
                          const SizedBox(height: 2),
                          Text(
                              '远端分辨率比窗口大时，自动切到最接近的受支持分辨率，按 1:1 像素显示、文字更清晰；断开后自动恢复远端原分辨率',
                              style: TextStyle(fontSize: 12, color: sub)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Switch(
                      value: bind.mainGetLocalOption(
                              key: 'lp_auto_fit_resolution') !=
                          'N',
                      onChanged: (v) async {
                        await bind.mainSetLocalOption(
                            key: 'lp_auto_fit_resolution',
                            value: v ? 'Y' : 'N');
                        if (mounted) setState(() {});
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------- 安全 ----------------
  Widget _securitySection(BuildContext context, bool dark, Color surface,
      Color border, Color text, Color sub) {
    final pwd = bind.mainGetLocalOption(key: 'lp_device_password');
    return Column(
      children: [
        _card(
          surface,
          border,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.verified_user_outlined,
                      size: 20, color: _accent),
                  const SizedBox(width: 8),
                  Text('独立访问密码',
                      style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: text)),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                  '每台设备使用各自独立的随机密码，不再共用统一密码。登录同一 LP 账号的设备连接时自动取用，无需手输；未登录账号无法从服务器取到密码。',
                  style: TextStyle(fontSize: 12.5, color: sub, height: 1.6)),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: dark
                      ? const Color(0xFF11151B)
                      : const Color(0xFFF6F7F9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        pwd.isEmpty
                            ? '尚未生成'
                            : (_showPassword ? pwd : '••••••••••••'),
                        style: TextStyle(
                            fontSize: 14,
                            fontFamily: 'monospace',
                            letterSpacing: 1.2,
                            color: text),
                      ),
                    ),
                    if (pwd.isNotEmpty)
                      IconButton(
                        tooltip: _showPassword ? '隐藏' : '显示',
                        icon: Icon(
                            _showPassword
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            size: 18,
                            color: sub),
                        onPressed: () =>
                            setState(() => _showPassword = !_showPassword),
                      ),
                    if (pwd.isNotEmpty)
                      _copyBtn(context, pwd, '访问密码已复制'),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: pwd.isEmpty ? null : _regeneratePassword,
                  icon: const Icon(Icons.refresh_rounded, size: 17),
                  label: const Text('重新生成密码'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _accent,
                    side: BorderSide(color: _accent.withOpacity(0.35)),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _card(
          surface,
          border,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('被控时隐藏连接管理窗口',
                        style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: text)),
                    const SizedBox(height: 2),
                    Text(
                        '开启后，别人连接本机时不显示“连接管理”小窗口（权限按钮和断开按钮也随之隐藏）。开启时会同时把连接接受方式设为“仅密码验证”（本机已用固定密码，行为不变）；下次被控时生效。',
                        style: TextStyle(fontSize: 12, color: sub)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Switch(
                value: option2bool('allow-hide-cm',
                    bind.mainGetOptionSync(key: 'allow-hide-cm')),
                onChanged: (v) async {
                  if (v) {
                    await bind.mainSetOption(
                        key: 'approve-mode', value: 'password');
                  }
                  await bind.mainSetOption(
                      key: 'allow-hide-cm',
                      value: bool2option('allow-hide-cm', v));
                  if (mounted) setState(() {});
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _regeneratePassword() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text('重新生成访问密码？'),
        content: const Text('生成后旧密码立即失效，同账号设备下次连接会自动使用新密码。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('重新生成')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final pwd = lpGenerateDevicePassword();
      final done =
          await bind.mainSetPermanentPasswordWithResult(password: pwd);
      if (!done) return;
      bind.mainSetLocalOption(key: 'lp_device_password', value: pwd);
      final myId = await bind.mainGetMyId();
      final uuid = await bind.mainGetUuid();
      await lpUploadDevicePassword(myId, uuid, pwd);
      if (mounted) setState(() {});
    } catch (_) {}
  }

  // ---------------- 网络 ----------------
  Widget _networkSection(BuildContext context, bool dark, Color surface,
      Color border, Color text, Color sub) {
    return Column(
      children: [
        _card(
          surface,
          border,
          child: Column(
            children: [
              _infoRow(text, sub, '服务器', 'rd.vectinfo.cn'),
              _divider(border),
              _infoRow(text, sub, '中继端口', 'rd.vectinfo.cn:21117'),
              _divider(border),
              _infoRow(text, sub, '连接方式', '直连优先（打洞 / 同局域网直连）'),
              _divider(border),
              _infoRow(text, sub, '失败回退', '自动切换到服务器中继'),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _card(
          surface,
          border,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.lock_outline_rounded, size: 18, color: sub),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                    '所有连接均使用内置密钥加密；同一路由器下的设备会优先走局域网直连，不经过服务器流量。',
                    style: TextStyle(fontSize: 12.5, color: sub, height: 1.6)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------- 关于 ----------------
  Widget _aboutSection(BuildContext context, bool dark, Color surface,
      Color border, Color text, Color sub) {
    return FutureBuilder<String>(
      future: bind.mainGetVersion(),
      builder: (context, snap) {
        final version = snap.data ?? '-';
        return Column(
          children: [
            _card(
              surface,
              border,
              child: Column(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: _accent,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(Icons.cast_connected_rounded,
                        color: Colors.white, size: 30),
                  ),
                  const SizedBox(height: 12),
                  Text('LP Remote',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: text)),
                  const SizedBox(height: 4),
                  Text('版本 $version',
                      style: TextStyle(fontSize: 12.5, color: sub)),
                  const SizedBox(height: 16),
                  _divider(border),
                  _infoRow(text, sub, '自建服务器', 'rd.vectinfo.cn'),
                  _divider(border),
                  _infoRow(text, sub, '基于', 'RustDesk 开源内核'),
                  _divider(border),
                  InkWell(
                    onTap: () => lpCheckUpdate(silent: false),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text('检查更新',
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: sub)),
                          ),
                          Text('更新号 $kLpUpdateBuild',
                              style: TextStyle(fontSize: 13.5, color: sub)),
                          const SizedBox(width: 6),
                          Icon(Icons.chevron_right_rounded,
                              size: 18, color: sub),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  // ---------------- 通用小部件 ----------------
  Widget _card(Color surface, Color border, {required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: child,
    );
  }

  Widget _divider(Color border) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Divider(height: 1, thickness: 1, color: border),
      );

  Widget _label(Color text, String s) => Text(s,
      style: TextStyle(
          fontSize: 13.5, fontWeight: FontWeight.w600, color: text));

  Widget _infoRow(Color text, Color sub, String label, String value,
      {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Text(label,
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w500, color: sub)),
          ),
          Flexible(
            flex: 3,
            child: Text(value,
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: text)),
          ),
          if (trailing != null) ...[const SizedBox(width: 4), trailing],
        ],
      ),
    );
  }

  Widget _copyBtn(BuildContext context, String value, String toast) {
    return IconButton(
      tooltip: '复制',
      icon: const Icon(Icons.copy_rounded, size: 17, color: Color(0xFF98A2B3)),
      onPressed: () {
        if (value.isEmpty) return;
        Clipboard.setData(ClipboardData(text: value));
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(toast),
          behavior: SnackBarBehavior.floating,
          width: 220,
          duration: const Duration(seconds: 1),
        ));
      },
    );
  }

  Widget _segmented<T>({
    required bool dark,
    required T value,
    required Map<T, String> options,
    required void Function(T)? onChanged,
  }) {
    final entries = options.entries.toList();
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF11151B) : const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        children: [
          for (final e in entries)
            Expanded(
              child: GestureDetector(
                onTap: onChanged == null ? null : () => onChanged(e.key),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: e.key == value
                        ? (dark ? const Color(0xFF232A35) : Colors.white)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: e.key == value
                        ? [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.06),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            )
                          ]
                        : null,
                  ),
                  child: Text(
                    e.value,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: e.key == value
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: e.key == value
                          ? _accent
                          : (dark
                              ? const Color(0xFF98A2B3)
                              : const Color(0xFF6B7280)),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _switchRow(Color text, Color sub, String title, String desc,
      {required bool isServer,
      required String optionKey,
      void Function(bool)? update}) {
    final getter =
        isServer ? mainGetBoolOptionSync : mainGetLocalBoolOptionSync;
    final setter = isServer ? mainSetBoolOption : mainSetLocalBoolOption;
    final fixed = isOptionFixed(optionKey);
    final ref = getter(optionKey).obs;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Obx(() => Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: text)),
                    const SizedBox(height: 2),
                    Text(desc, style: TextStyle(fontSize: 12, color: sub)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Switch(
                value: ref.value,
                onChanged: fixed
                    ? null
                    : (v) async {
                        await setter(optionKey, v);
                        ref.value = getter(optionKey);
                        update?.call(ref.value);
                      },
              ),
            ],
          )),
    );
  }
}

class _NavItem {
  final String label;
  final IconData icon;
  const _NavItem(this.label, this.icon);
}

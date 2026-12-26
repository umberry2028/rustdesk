import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../common.dart';
import '../../common/formatter/id_formatter.dart';
import '../../lp_glass.dart';
import '../../models/peer_model.dart';
import '../../models/platform_model.dart';
import '../lp_api.dart';
import '../lp_device_profile.dart';
import 'dialog.dart';
import 'lp_peer_ui.dart';

const Color _kDanger = Color(0xFFE5484D);

Peer? _lpFindPeer(String id) {
  for (final p in gFFI.groupModel.peers) {
    if (p.id == id) return p;
  }
  return null;
}

String _lpLocalAlias(String id) {
  try {
    return bind.mainGetPeerOptionSync(id: id, key: 'alias');
  } catch (_) {
    return '';
  }
}

String _lpCleanBasicOs(String raw) {
  var s = raw.trim();
  final i = s.indexOf(' / ');
  if (i >= 0) s = s.substring(i + 3);
  return s;
}

/// LP Remote：设备详情页（封面 + 进入桌面 + 文件传输 / 观看模式 / 终端 / 更多）。
class LpDeviceDetailPage extends StatefulWidget {
  final String peerId;
  final String initialName;

  const LpDeviceDetailPage(
      {Key? key, required this.peerId, this.initialName = ''})
      : super(key: key);

  @override
  State<LpDeviceDetailPage> createState() => _LpDeviceDetailPageState();
}

class _LpDeviceDetailPageState extends State<LpDeviceDetailPage> {
  Peers? _peersModel;
  String _alias = '';
  Map<String, dynamic>? _sysinfo;
  int _coverRefresh = 0;
  bool _removing = false;

  @override
  void initState() {
    super.initState();
    _alias = _lpLocalAlias(widget.peerId);
    _peersModel = gFFI.groupModel.peersModel;
    _peersModel!.addListener(_onPeersChanged);
    _loadSysinfo();
  }

  @override
  void dispose() {
    _peersModel?.removeListener(_onPeersChanged);
    super.dispose();
  }

  void _onPeersChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadSysinfo() async {
    final d = await lpFetchPeerSysinfo(widget.peerId);
    if (mounted) setState(() => _sysinfo = d);
  }

  String _displayName(Peer? peer) {
    if (_alias.isNotEmpty) return _alias;
    if (peer != null) return lpPeerDisplayName(peer);
    if (widget.initialName.isNotEmpty) return widget.initialName;
    return formatID(widget.peerId);
  }

  String _infoSummary() {
    final info = (_sysinfo?['info'] as Map?) ?? {};
    final basic = (_sysinfo?['basic'] as Map?) ?? {};
    final os = (info['os'] ?? '').toString().trim().isNotEmpty
        ? info['os'].toString().trim()
        : _lpCleanBasicOs((basic['os'] ?? '').toString());
    final cpu = (info['cpu'] ?? '').toString().trim().isNotEmpty
        ? info['cpu'].toString().trim()
        : (basic['cpu'] ?? '').toString().trim();
    final parts = <String>[];
    if (os.isNotEmpty) parts.add(os);
    if (cpu.isNotEmpty) parts.add(cpu);
    if (parts.isEmpty) return '查看硬件与系统信息';
    return parts.join(' · ');
  }

  void _enterDesktop() => connect(context, widget.peerId);

  void _connectFileTransfer() =>
      connect(context, widget.peerId, isFileTransfer: true);

  void _connectTerminal() =>
      connect(context, widget.peerId, isTerminal: true);

  void _connectWatchOnly() {
    if (!isMobile) {
      connect(context, widget.peerId);
      showToast('已连接，可在工具栏切换“观看模式”');
      return;
    }
    connect(context, widget.peerId, viewOnly: true);
  }

  void _rename() {
    final peer = _lpFindPeer(widget.peerId);
    renameDialog(
      oldName: _displayName(peer),
      onSubmit: (String newName) async {
        final trimmed = newName.trim();
        await bind.mainSetPeerAlias(id: widget.peerId, alias: trimmed);
        if (mounted) setState(() => _alias = trimmed);
        final ok = await lpSyncPeerAlias(widget.peerId, trimmed);
        if (ok) {
          await gFFI.groupModel.pull(force: true);
        }
        if (mounted) setState(() {});
      },
    );
  }

  Future<void> _openInfo() async {
    final peer = _lpFindPeer(widget.peerId);
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LpDeviceInfoPage(
          peerId: widget.peerId,
          initialName: _displayName(peer),
        ),
      ),
    );
    if (mounted) {
      setState(() => _alias = _lpLocalAlias(widget.peerId));
      _loadSysinfo();
    }
  }

  Future<void> _confirmRemove() async {
    if (_removing) return;
    final peer = _lpFindPeer(widget.peerId);
    final name = _displayName(peer);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('删除设备'),
        content: Text(
          '确定从账号设备列表中移除「$name」吗？\n移除后该设备将不再显示，设备重新登录同一账号后可恢复。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除', style: TextStyle(color: _kDanger)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _removing = true);
    final done = await lpRemovePeer(widget.peerId);
    if (!done) {
      if (mounted) {
        setState(() => _removing = false);
        showToast('删除失败，请稍后重试');
      }
      return;
    }
    try {
      await bind.mainSetPeerAlias(id: widget.peerId, alias: '');
    } catch (_) {}
    LpCoverCache.invalidate(widget.peerId);
    await gFFI.groupModel.pull(force: true);
    if (mounted) {
      showToast('已删除设备');
      Navigator.of(context).pop();
    }
  }

  void _showMoreSheet() {
    final dark = LpBrand.isDark(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF171D27) : Colors.white,
            borderRadius: BorderRadius.circular(18),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _sheetItem(Icons.drive_file_rename_outline_rounded, '重命名', () {
                Navigator.of(ctx).pop();
                _rename();
              }),
              _sheetItem(Icons.info_outline_rounded, '设备信息', () {
                Navigator.of(ctx).pop();
                _openInfo();
              }),
              _sheetItem(Icons.refresh_rounded, '刷新封面', () {
                Navigator.of(ctx).pop();
                LpCoverCache.invalidate(widget.peerId);
                setState(() => _coverRefresh++);
                _loadSysinfo();
              }),
              _sheetItem(Icons.copy_rounded, '复制设备 ID', () {
                Navigator.of(ctx).pop();
                Clipboard.setData(ClipboardData(text: widget.peerId));
                showToast('已复制设备 ID');
              }),
              Divider(
                  height: 1,
                  color: (dark ? Colors.white : Colors.black).withOpacity(0.06)),
              _sheetItem(Icons.delete_outline_rounded, '删除设备', () {
                Navigator.of(ctx).pop();
                _confirmRemove();
              }, color: _kDanger),
              const SizedBox(height: 4),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sheetItem(IconData icon, String label, VoidCallback onTap,
      {Color? color}) {
    final c = color ??
        (Theme.of(context).textTheme.titleLarge?.color ?? Colors.black87);
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 52,
        child: Row(
          children: [
            const SizedBox(width: 18),
            Icon(icon, size: 21, color: c),
            const SizedBox(width: 14),
            Text(label,
                style: TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w500, color: c)),
            const Spacer(),
            const SizedBox(width: 18),
          ],
        ),
      ),
    );
  }

  Widget _circleBtn(IconData icon, VoidCallback onTap) {
    return Material(
      color: Colors.black.withOpacity(0.28),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 38,
          height: 38,
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }

  Widget _buildCoverHeader(
      BuildContext context, String name, bool online, String platform) {
    final topPad = MediaQuery.of(context).padding.top;
    return SizedBox(
      height: 264 + topPad,
      child: Stack(
        fit: StackFit.expand,
        children: [
          LpDeviceCover(
            peerId: widget.peerId,
            platform: platform,
            radius: 0,
            fallbackIconSize: 58,
            refresh: _coverRefresh > 0,
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withOpacity(0.32),
                  Colors.transparent,
                  Colors.black.withOpacity(0.45),
                ],
                stops: const [0.0, 0.45, 1.0],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                child: Row(
                  children: [
                    _circleBtn(Icons.arrow_back_ios_new_rounded,
                        () => Navigator.of(context).maybePop()),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.38),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: online
                                  ? const Color(0xFF34D399)
                                  : const Color(0xFF9CA3AF),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(online ? '在线' : '离线',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          shadows: [
                            Shadow(
                                color: Colors.black38, blurRadius: 6),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _circleBtn(Icons.more_horiz_rounded, _showMoreSheet),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 30,
            child: Center(
              child: Material(
                color: Colors.black.withOpacity(0.34),
                borderRadius: BorderRadius.circular(24),
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: _enterDesktop,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 22, vertical: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                          color: Colors.white.withOpacity(0.55), width: 1),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Text('进入桌面',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w600)),
                        SizedBox(width: 2),
                        Icon(Icons.chevron_right_rounded,
                            color: Colors.white, size: 21),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionItem(
      BuildContext context, IconData icon, String label, VoidCallback onTap) {
    final c = Theme.of(context).textTheme.titleLarge?.color ?? Colors.black87;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 25, color: c),
              const SizedBox(height: 7),
              Text(label,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: c)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionsCard(BuildContext context) {
    return LpGlassPanel(
      radius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      child: Row(
        children: [
          _actionItem(context, Icons.swap_horiz_rounded, '文件传输',
              _connectFileTransfer),
          _actionItem(context, Icons.visibility_outlined, '观看模式',
              _connectWatchOnly),
          _actionItem(context, Icons.terminal_rounded, '终端',
              _connectTerminal),
          _actionItem(context, Icons.grid_view_rounded, '更多', _showMoreSheet),
        ],
      ),
    );
  }

  Widget _buildInfoCard(BuildContext context) {
    final sub = Theme.of(context).textTheme.bodySmall?.color?.withOpacity(0.72) ??
        Colors.grey;
    return LpGlassPanel(
      radius: 16,
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _openInfo,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('设备信息',
                        style: TextStyle(
                            fontSize: 14.5, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Text(
                      _infoSummary(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12.5, color: sub, height: 1.35),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 22, color: sub),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRemoveCard(BuildContext context) {
    return LpGlassPanel(
      radius: 16,
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _removing ? null : _confirmRemove,
        child: const SizedBox(
          height: 52,
          child: Center(
            child: Text(
              '删除设备',
              style: TextStyle(
                  color: _kDanger,
                  fontSize: 15,
                  fontWeight: FontWeight.w500),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final peer = _lpFindPeer(widget.peerId);
    final name = _displayName(peer);
    final online = peer?.online ?? false;
    final platform = peer?.platform ?? '';
    final sub = Theme.of(context).textTheme.bodySmall?.color?.withOpacity(0.62) ??
        Colors.grey;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: LpGlassBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildCoverHeader(context, name, online, platform),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                  child: Column(
                    children: [
                      _buildActionsCard(context),
                      const SizedBox(height: 12),
                      _buildInfoCard(context),
                      const SizedBox(height: 12),
                      _buildRemoveCard(context),
                      const SizedBox(height: 18),
                      Text(
                        '设备 ID  ${formatID(widget.peerId)}',
                        style: TextStyle(fontSize: 12, color: sub),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// LP Remote：设备信息页（名称 / 主板 / 处理器 / 网卡 / 总内存 / 系统版本 / 显卡）。
class LpDeviceInfoPage extends StatefulWidget {
  final String peerId;
  final String initialName;

  const LpDeviceInfoPage(
      {Key? key, required this.peerId, this.initialName = ''})
      : super(key: key);

  @override
  State<LpDeviceInfoPage> createState() => _LpDeviceInfoPageState();
}

class _LpDeviceInfoPageState extends State<LpDeviceInfoPage> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String _alias = '';

  @override
  void initState() {
    super.initState();
    _alias = _lpLocalAlias(widget.peerId);
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final d = await lpFetchPeerSysinfo(widget.peerId);
    if (!mounted) return;
    setState(() {
      _data = d;
      _loading = false;
    });
  }

  String _displayName() {
    if (_alias.isNotEmpty) return _alias;
    final peer = _lpFindPeer(widget.peerId);
    if (peer != null) return lpPeerDisplayName(peer);
    if (widget.initialName.isNotEmpty) return widget.initialName;
    return formatID(widget.peerId);
  }

  Map get _info => (_data?['info'] as Map?) ?? const {};
  Map get _basic => (_data?['basic'] as Map?) ?? const {};

  String _value(String key) {
    final s = (_info[key] ?? '').toString().trim();
    if (s.isNotEmpty) return s;
    switch (key) {
      case 'cpu':
        return (_basic['cpu'] ?? '').toString().trim();
      case 'memory':
        return (_basic['memory'] ?? '').toString().trim();
      case 'os':
        return _lpCleanBasicOs((_basic['os'] ?? '').toString());
    }
    return '';
  }

  void _rename() {
    renameDialog(
      oldName: _displayName(),
      onSubmit: (String newName) async {
        final trimmed = newName.trim();
        await bind.mainSetPeerAlias(id: widget.peerId, alias: trimmed);
        if (mounted) setState(() => _alias = trimmed);
        final ok = await lpSyncPeerAlias(widget.peerId, trimmed);
        if (ok) {
          await gFFI.groupModel.pull(force: true);
        }
        if (mounted) setState(() {});
      },
    );
  }

  Future<void> _remove() async {
    final name = _displayName();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('删除设备'),
        content: Text(
          '确定从账号设备列表中移除「$name」吗？\n移除后该设备将不再显示，设备重新登录同一账号后可恢复。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除', style: TextStyle(color: _kDanger)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final done = await lpRemovePeer(widget.peerId);
    if (!done) {
      if (mounted) showToast('删除失败，请稍后重试');
      return;
    }
    try {
      await bind.mainSetPeerAlias(id: widget.peerId, alias: '');
    } catch (_) {}
    LpCoverCache.invalidate(widget.peerId);
    await gFFI.groupModel.pull(force: true);
    if (mounted) {
      showToast('已删除设备');
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

  Widget _infoRow(BuildContext context, String label, String value,
      {bool last = false}) {
    final dark = LpBrand.isDark(context);
    final sub =
        Theme.of(context).textTheme.bodySmall?.color?.withOpacity(0.72) ??
            Colors.grey;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 72,
                child: Text(label,
                    style: const TextStyle(
                        fontSize: 14.5, fontWeight: FontWeight.w500)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  value.isEmpty ? '—' : value,
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 14, color: sub, height: 1.35),
                ),
              ),
            ],
          ),
        ),
        if (!last)
          Divider(
              height: 1,
              color: (dark ? Colors.white : Colors.black).withOpacity(0.06)),
      ],
    );
  }

  Widget _card(BuildContext context, Widget child) {
    return LpGlassPanel(
      radius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sub =
        Theme.of(context).textTheme.bodySmall?.color?.withOpacity(0.72) ??
            Colors.grey;
    final hasAny = ['board', 'cpu', 'mac', 'memory', 'os', 'gpu']
        .any((k) => _value(k).isNotEmpty);
    return LpGlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: Text(_displayName(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        ),
        body: _loading
            ? const Center(
                child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2)),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
                children: [
                  _card(
                    context,
                    InkWell(
                      onTap: _rename,
                      child: SizedBox(
                        height: 54,
                        child: Row(
                          children: [
                            const Text('名称',
                                style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w500)),
                            const Spacer(),
                            Flexible(
                              child: Text(
                                _displayName(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 14.5,
                                    color: sub,
                                    fontWeight: FontWeight.w500),
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(Icons.chevron_right_rounded,
                                size: 20, color: sub),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (!hasAny)
                    _card(
                      context,
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 22),
                        child: Text(
                          '该设备尚未上报硬件信息。\n在电脑端升级到 2.0.16 及以上版本并启动后会自动上报。',
                          textAlign: TextAlign.center,
                          style:
                              TextStyle(fontSize: 13, color: sub, height: 1.6),
                        ),
                      ),
                    )
                  else
                    _card(
                      context,
                      Column(
                        children: [
                          _infoRow(context, '主板', _value('board')),
                          _infoRow(context, '处理器', _value('cpu')),
                          _infoRow(context, '网卡', _value('mac')),
                          _infoRow(context, '总内存', _value('memory')),
                          _infoRow(context, '系统版本', _value('os')),
                          _infoRow(context, '显卡', _value('gpu'), last: true),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  _card(
                    context,
                    InkWell(
                      onTap: _load,
                      child: SizedBox(
                        height: 50,
                        child: Center(
                          child: Text('刷新信息',
                              style: TextStyle(
                                  color: LpBrand.blue,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w500)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  LpGlassPanel(
                    radius: 16,
                    padding: EdgeInsets.zero,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: _remove,
                      child: const SizedBox(
                        height: 52,
                        child: Center(
                          child: Text('删除设备',
                              style: TextStyle(
                                  color: _kDanger,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: Text(
                      '设备 ID  ${formatID(widget.peerId)}',
                      style: TextStyle(fontSize: 12, color: sub),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

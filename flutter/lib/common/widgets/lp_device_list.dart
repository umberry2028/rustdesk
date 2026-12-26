import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../common.dart';
import '../../common/formatter/id_formatter.dart';
import '../../consts.dart';
import '../../models/peer_model.dart';
import '../../models/platform_model.dart';
import '../lp_api.dart';
import 'dialog.dart';
import 'login.dart';

/// LP Remote：手机端已移除被控能力，Android 设备不再作为可连接设备展示。
/// 过滤掉历史遗留的手机记录（早期版本登记过），避免列表里出现永远离线的设备。
List<Peer> lpVisiblePeers(Iterable<Peer> peers) => peers
    .where((e) => e.platform != kPeerPlatformAndroid)
    .toList(growable: false);

/// LP Remote：极简设备列表（电脑端与手机端共用）。
/// 一行一台设备：系统图标 + 在线状态圆点 + 设备名 + 设备代码，点一下直接连接。
class LpDeviceList extends StatefulWidget {
  final EdgeInsetsGeometry padding;

  const LpDeviceList({
    Key? key,
    this.padding = const EdgeInsets.symmetric(vertical: 4),
  }) : super(key: key);

  @override
  State<LpDeviceList> createState() => _LpDeviceListState();
}

class _LpDeviceListState extends State<LpDeviceList> {
  Timer? _onlineTimer;
  Peers? _peersModel;
  String _lastPeerIds = '';
  Map<String, String> _aliases = {};
  int _aliasTick = 0;

  @override
  void initState() {
    super.initState();
    _peersModel = gFFI.groupModel.peersModel;
    _peersModel!.addListener(_onPeersChanged);
    _onlineTimer =
        Timer.periodic(const Duration(seconds: 6), (_) => _queryOnlines());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (gFFI.userModel.isLogin) {
        gFFI.groupModel.pull(force: false);
      }
      _queryOnlines();
      _refreshAliases();
      lpEnsureDevicePassword();
    });
  }

  void _onPeersChanged() {
    if (!mounted) return;
    final sig = lpVisiblePeers(gFFI.groupModel.peers).map((e) => e.id).join(',');
    if (sig != _lastPeerIds) {
      _lastPeerIds = sig;
      _queryOnlines();
    }
    setState(() {});
  }

  void _queryOnlines() {
    if (!mounted || !gFFI.userModel.isLogin) return;
    final ids = lpVisiblePeers(gFFI.groupModel.peers)
        .map((e) => e.id)
        .toList(growable: false);
    if (ids.isNotEmpty) {
      bind.queryOnlines(ids: ids);
    }
    // 每两轮（约 12 秒）同步一次服务端备注名，保证多设备备注一致
    _aliasTick++;
    if (_aliasTick % 2 == 0) {
      _refreshAliases();
    }
  }

  Future<void> _refreshAliases() async {
    if (!mounted || !gFFI.userModel.isLogin) return;
    final map = await lpFetchPeerAliases();
    if (map == null || !mounted) return;
    // 服务端备注被清空的设备，本机同步清掉（仅当本机别名等于旧的服务端备注时）
    final removed = _aliases.keys.where((id) => !map.containsKey(id)).toList();
    for (final id in removed) {
      try {
        final local = bind.mainGetPeerOptionSync(id: id, key: 'alias');
        if (local.isNotEmpty && local == _aliases[id]) {
          bind.mainSetPeerAlias(id: id, alias: '');
        }
      } catch (_) {}
    }
    final changed = map.length != _aliases.length ||
        map.entries.any((e) => _aliases[e.key] != e.value);
    if (changed) {
      setState(() {
        _aliases = map;
      });
    }
    // 把服务端备注写回本机别名，让传统列表/收藏等视图也一致
    map.forEach((id, alias) {
      try {
        final local = bind.mainGetPeerOptionSync(id: id, key: 'alias');
        if (local != alias) {
          bind.mainSetPeerAlias(id: id, alias: alias);
        }
      } catch (_) {}
    });
  }

  void _onAliasChanged(String id, String alias) {
    if (!mounted) return;
    final next = Map<String, String>.from(_aliases);
    if (alias.isEmpty) {
      next.remove(id);
    } else {
      next[id] = alias;
    }
    setState(() {
      _aliases = next;
    });
  }

  @override
  void dispose() {
    _onlineTimer?.cancel();
    _peersModel?.removeListener(_onPeersChanged);
    super.dispose();
  }

  Widget _hint(BuildContext context,
      {required IconData icon,
      required String title,
      String? hint,
      Widget? action}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final subColor =
        Theme.of(context).textTheme.bodySmall?.color?.withOpacity(0.62) ??
            Colors.grey;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF1B222D) : const Color(0xFFEEF3FF),
                shape: BoxShape.circle,
              ),
              child: Icon(icon,
                  size: 30,
                  color: dark
                      ? const Color(0xFF7FA4FF)
                      : const Color(0xFF2F6BFF)),
            ),
            const SizedBox(height: 16),
            Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2)),
            if (hint != null) ...[
              const SizedBox(height: 8),
              Text(hint,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: subColor, height: 1.6)),
            ],
            if (action != null) ...[
              const SizedBox(height: 18),
              action,
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (!gFFI.userModel.isLogin) {
        return _hint(
          context,
          icon: Icons.person_outline,
          title: '登录后查看名下设备',
          hint: '登录 LP 账号，名下设备会自动出现在这里，点一下即可连接。',
          action: FilledButton(
            onPressed: () => loginDialog(),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
            ),
            child: const Text('登录账号'),
          ),
        );
      }
      if (gFFI.userModel.networkError.isNotEmpty) {
        return _hint(
          context,
          icon: Icons.wifi_off,
          title: '网络异常',
          hint: '请检查网络后重试',
          action: TextButton(
            onPressed: () => gFFI.userModel.refreshCurrentUser(),
            child: const Text('重试'),
          ),
        );
      }
      final peers = lpVisiblePeers(gFFI.groupModel.peers);
      if (peers.isEmpty) {
        if (gFFI.groupModel.groupLoading.value) {
          return const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        return _hint(
          context,
          icon: Icons.devices_other,
          title: '还没有设备',
          hint: '在另一台电脑上安装 LP Remote 并登录同一个账号，\n设备会自动出现在这里。',
          action: TextButton(
            onPressed: () => gFFI.groupModel.pull(force: true),
            child: const Text('刷新'),
          ),
        );
      }
      final dark = Theme.of(context).brightness == Brightness.dark;
      final divider = (dark ? Colors.white : Colors.black).withOpacity(0.06);
      final list = ListView.separated(
        padding: widget.padding,
        itemCount: peers.length,
        separatorBuilder: (_, __) => Divider(
          height: 1,
          thickness: 1,
          indent: 76,
          endIndent: 18,
          color: divider,
        ),
        itemBuilder: (context, index) => _LpDeviceRow(
          peer: peers[index],
          serverAlias: _aliases[peers[index].id] ?? '',
          onAliasChanged: _onAliasChanged,
        ),
      );
      if (!isDesktop) return list;
      // 电脑端：设备列表做成一张干净的白色卡片，页面底色为淡灰，层次更自然。
      return Container(
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF161B23) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: dark ? const Color(0xFF242C38) : const Color(0xFFE9EDF4)),
          boxShadow: [
            if (!dark)
              BoxShadow(
                color: const Color(0xFF0F172A).withOpacity(0.04),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: list,
      );
    });
  }
}

class _LpDeviceRow extends StatefulWidget {
  final Peer peer;
  final String serverAlias;
  final void Function(String id, String alias)? onAliasChanged;

  const _LpDeviceRow(
      {Key? key,
      required this.peer,
      this.serverAlias = '',
      this.onAliasChanged})
      : super(key: key);

  @override
  State<_LpDeviceRow> createState() => _LpDeviceRowState();
}

class _LpDeviceRowState extends State<_LpDeviceRow> {
  String _alias = '';

  Peer get peer => widget.peer;

  @override
  void initState() {
    super.initState();
    _loadAlias();
  }

  @override
  void didUpdateWidget(covariant _LpDeviceRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.peer.id != widget.peer.id ||
        oldWidget.serverAlias != widget.serverAlias) {
      _loadAlias();
    }
  }
  void _loadAlias() {
    try {
      _alias = bind.mainGetPeerOptionSync(id: peer.id, key: 'alias');
    } catch (_) {
      _alias = '';
    }
  }

  void _rename() {
    final oldName = _displayName();
    renameDialog(
      oldName: oldName,
      onSubmit: (String newName) async {
        await bind.mainSetPeerAlias(id: peer.id, alias: newName);
        if (mounted) {
          setState(() {
            _alias = newName;
          });
        }
        // 同步到服务端（全账号生效），再刷新列表让其他设备也看到新名字
        final ok = await lpSyncPeerAlias(peer.id, newName);
        if (ok) {
          widget.onAliasChanged?.call(peer.id, newName);
          gFFI.groupModel.pull(force: true);
        }
      },
    );
  }

  Future<void> _onTap() async {
    String myId = '';
    try {
      myId = await bind.mainGetMyId();
    } catch (_) {}
    if (myId.isNotEmpty && peer.id == myId) {
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          icon: const Icon(Icons.warning_amber_rounded,
              color: Color(0xFFF59E0B), size: 34),
          title: const Text('这是本机设备'),
          content: const Text(
            '不能连接本机自己，否则会出现画面递归或卡死。\n请选择其他设备。',
            textAlign: TextAlign.center,
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
      return;
    }
    connect(context, peer.id);
  }

  IconData _osIcon(String platform) {
    switch (platform) {
      case kPeerPlatformWindows:
        return Icons.desktop_windows_rounded;
      case kPeerPlatformAndroid:
        return Icons.smartphone_rounded;
      case kPeerPlatformMacOS:
        return Icons.laptop_mac_rounded;
      case kPeerPlatformLinux:
        return Icons.computer_rounded;
      default:
        return Icons.devices_other_rounded;
    }
  }

  Color _osColor(String platform) {
    switch (platform) {
      case kPeerPlatformWindows:
        return const Color(0xFF2F6BFF);
      case kPeerPlatformAndroid:
        return const Color(0xFF16A34A);
      case kPeerPlatformMacOS:
        return const Color(0xFF7C5CFF);
      case kPeerPlatformLinux:
        return const Color(0xFFEA8A1F);
      default:
        return const Color(0xFF64748B);
    }
  }

  String _displayName() {
    if (widget.serverAlias.isNotEmpty) return widget.serverAlias;
    if (_alias.isNotEmpty) return _alias;
    if (peer.alias.isNotEmpty) return peer.alias;
    if (peer.hostname.isNotEmpty) return peer.hostname;
    return formatID(peer.id);
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        Theme.of(context).textTheme.titleLarge?.color ?? Colors.black87;
    final subColor =
        Theme.of(context).textTheme.bodySmall?.color?.withOpacity(0.62) ??
            Colors.grey;
    final online = peer.online;
    final osColor = _osColor(peer.platform);
    final offlineColor =
        dark ? const Color(0xFF6B7484) : const Color(0xFF9AA3B2);
    final statusColor = online ? const Color(0xFF22C55E) : offlineColor;
    final hPad = isDesktop ? 18.0 : 16.0;
    final vPad = isDesktop ? 14.0 : 13.0;
    final dotBorder = dark
        ? const Color(0xFF161B23)
        : (isDesktop ? Colors.white : Theme.of(context).scaffoldBackgroundColor);
    return InkWell(
      onTap: _onTap,
      onLongPress: _rename,
      onSecondaryTap: _rename,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
        child: Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: osColor.withOpacity(dark ? 0.18 : 0.10),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    _osIcon(peer.platform),
                    size: 21,
                    color: osColor,
                  ),
                ),
                Positioned(
                  right: -1,
                  bottom: -1,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: dotBorder, width: 2),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _displayName(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: isDesktop ? 15.5 : 16,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.1,
                      height: 1.25,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          formatID(peer.id),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: subColor,
                            letterSpacing: 0.5,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        width: 3,
                        height: 3,
                        decoration: BoxDecoration(
                          color: subColor.withOpacity(0.6),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        online ? '在线' : '离线',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: online
                              ? const Color(0xFF16A34A)
                              : offlineColor,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: '重命名',
              icon: Icon(Icons.edit_outlined,
                  size: 17, color: subColor.withOpacity(0.7)),
              splashRadius: 18,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              onPressed: _rename,
            ),
            Icon(Icons.chevron_right_rounded,
                size: 21, color: subColor.withOpacity(0.55)),
          ],
        ),
      ),
    );
  }
}

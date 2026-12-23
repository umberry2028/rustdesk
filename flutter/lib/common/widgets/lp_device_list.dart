import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../common.dart';
import '../../common/formatter/id_formatter.dart';
import '../../consts.dart';
import '../../models/peer_model.dart';
import '../../models/platform_model.dart';
import 'dialog.dart';
import 'login.dart';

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
    });
  }

  void _onPeersChanged() {
    if (mounted) setState(() {});
  }

  void _queryOnlines() {
    if (!mounted || !gFFI.userModel.isLogin) return;
    final ids = gFFI.groupModel.peers.map((e) => e.id).toList(growable: false);
    if (ids.isEmpty) return;
    bind.queryOnlines(ids: ids);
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
    final subColor =
        Theme.of(context).textTheme.bodySmall?.color?.withOpacity(0.6) ??
            Colors.grey;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 36, color: subColor),
            const SizedBox(height: 12),
            Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w600)),
            if (hint != null) ...[
              const SizedBox(height: 6),
              Text(hint,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: subColor, height: 1.5)),
            ],
            if (action != null) ...[
              const SizedBox(height: 16),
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
      final peers = gFFI.groupModel.peers;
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
          hint: '在另一台电脑或手机上安装 LP Remote 并登录同一个账号，\n设备会自动出现在这里。',
          action: TextButton(
            onPressed: () => gFFI.groupModel.pull(force: true),
            child: const Text('刷新'),
          ),
        );
      }
      final divider = Theme.of(context).dividerColor.withOpacity(0.5);
      return ListView.separated(
        padding: widget.padding,
        itemCount: peers.length,
        separatorBuilder: (_, __) => Divider(
          height: 1,
          thickness: 1,
          indent: 70,
          endIndent: 16,
          color: divider,
        ),
        itemBuilder: (context, index) => _LpDeviceRow(peer: peers[index]),
      );
    });
  }
}

class _LpDeviceRow extends StatefulWidget {
  final Peer peer;

  const _LpDeviceRow({Key? key, required this.peer}) : super(key: key);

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
    if (oldWidget.peer.id != widget.peer.id) {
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
      },
    );
  }

  IconData _osIcon(String platform) {
    switch (platform) {
      case kPeerPlatformWindows:
        return Icons.desktop_windows_outlined;
      case kPeerPlatformAndroid:
        return Icons.smartphone;
      case kPeerPlatformMacOS:
        return Icons.laptop_mac;
      case kPeerPlatformLinux:
        return Icons.computer;
      default:
        return Icons.devices_other;
    }
  }

  String _displayName() {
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
        Theme.of(context).textTheme.bodySmall?.color?.withOpacity(0.6) ??
            Colors.grey;
    final online = peer.online;
    return InkWell(
      onTap: () => connect(context, peer.id),
      onLongPress: _rename,
      onSecondaryTap: _rename,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0xFF1E2633)
                        : const Color(0xFFF1F4F8),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    _osIcon(peer.platform),
                    size: 20,
                    color: dark
                        ? Colors.white70
                        : const Color(0xFF5B6577),
                  ),
                ),
                Positioned(
                  right: -1,
                  bottom: -1,
                  child: Container(
                    width: 11,
                    height: 11,
                    decoration: BoxDecoration(
                      color: online
                          ? const Color(0xFF22C55E)
                          : const Color(0xFFBFC6D1),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color:
                            dark ? const Color(0xFF121821) : Colors.white,
                        width: 2,
                      ),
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
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    formatID(peer.id),
                    style: TextStyle(
                      fontSize: 12,
                      color: subColor,
                      letterSpacing: 0.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: '重命名',
              icon: Icon(Icons.edit_outlined,
                  size: 18, color: subColor.withOpacity(0.75)),
              splashRadius: 18,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              onPressed: _rename,
            ),
            Icon(Icons.chevron_right, size: 20, color: subColor.withOpacity(0.7)),
          ],
        ),
      ),
    );
  }
}

import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../common.dart';
import '../../common/formatter/id_formatter.dart';
import '../../consts.dart';
import '../../lp_glass.dart';
import '../../models/peer_model.dart';
import '../../models/platform_model.dart';
import '../lp_api.dart';
import '../lp_device_profile.dart';
import 'lp_device_detail.dart';
import 'lp_peer_ui.dart';
import 'login.dart';

/// LP Remote：手机端已移除被控能力，Android 设备不再作为可连接设备展示。
/// 过滤掉历史遗留的手机记录（早期版本登记过），避免列表里出现永远离线的设备。
List<Peer> lpVisiblePeers(Iterable<Peer> peers) => peers
    .where((e) => e.platform != kPeerPlatformAndroid)
    .toList(growable: false);

/// LP Remote：极简设备列表（电脑端与手机端共用）。
/// 默认展示“在线设备”分组（可折叠），右上角可切换“全部设备”；
/// 卡片带封面图，点一下直接连接，点右侧箭头或长按进入设备详情页。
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
  bool _showAll = false;
  bool _onlineExpanded = true;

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
      // 稍等启动流程稳定后再采集并上报本机硬件信息与封面（仅 Windows 被控端）
      Future.delayed(const Duration(seconds: 4), () => lpSyncDeviceProfile());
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

  @override
  void dispose() {
    _onlineTimer?.cancel();
    _peersModel?.removeListener(_onPeersChanged);
    super.dispose();
  }

  String _localAlias(String id) {
    try {
      return bind.mainGetPeerOptionSync(id: id, key: 'alias');
    } catch (_) {
      return '';
    }
  }

  String _displayName(Peer peer) {
    return lpPeerDisplayName(peer,
        serverAlias: _aliases[peer.id] ?? '', localAlias: _localAlias(peer.id));
  }

  Future<void> _openDetail(Peer peer) async {
    final name = _displayName(peer);
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LpDeviceDetailPage(peerId: peer.id, initialName: name),
      ),
    );
    if (!mounted) return;
    _refreshAliases();
    setState(() {});
  }

  Future<void> _connectPeer(Peer peer) async {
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

  Widget _pillButton(BuildContext context, IconData icon, String label,
      VoidCallback onTap) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg =
        Theme.of(context).textTheme.titleLarge?.color ?? Colors.black87;
    return Material(
      color: dark ? const Color(0xFF1B222D) : Colors.white,
      shape: StadiumBorder(
        side: BorderSide(
            color: dark ? const Color(0xFF2A3444) : const Color(0xFFE4E9F2)),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: fg.withOpacity(0.75)),
              const SizedBox(width: 5),
              Text(label,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: fg.withOpacity(0.85))),
            ],
          ),
        ),
      ),
    );
  }

  Widget _groupHeader(
    BuildContext context, {
    required String title,
    required int count,
    bool? expanded,
    VoidCallback? onTitleTap,
    required String trailingLabel,
    required IconData trailingIcon,
    required VoidCallback onTrailing,
  }) {
    final sub =
        Theme.of(context).textTheme.bodySmall?.color?.withOpacity(0.72) ??
            Colors.grey;
    final titleRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title,
            style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: sub,
                letterSpacing: 0.3)),
        const SizedBox(width: 5),
        Text('$count',
            style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: sub,
                letterSpacing: 0.3)),
        if (expanded != null) ...[
          const SizedBox(width: 1),
          Icon(expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
              size: 19, color: sub),
        ],
      ],
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(isDesktop ? 12 : 20, 8, isDesktop ? 8 : 12, 10),
      child: Row(
        children: [
          if (onTitleTap != null)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onTitleTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                child: titleRow,
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
              child: titleRow,
            ),
          const Spacer(),
          _pillButton(context, trailingIcon, trailingLabel, onTrailing),
        ],
      ),
    );
  }

  Widget _noOnlineCard(BuildContext context, int total) {
    final sub =
        Theme.of(context).textTheme.bodySmall?.color?.withOpacity(0.62) ??
            Colors.grey;
    return Container(
      margin: EdgeInsets.fromLTRB(isDesktop ? 4 : 12, 6, isDesktop ? 4 : 12, 10),
      padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
      decoration: lpGlassDecoration(context, radius: 16),
      child: Column(
        children: [
          Icon(Icons.wifi_off_rounded, size: 34, color: sub),
          const SizedBox(height: 10),
          Text('当前没有在线设备',
              style: TextStyle(
                  fontSize: 14.5, fontWeight: FontWeight.w600, color: sub)),
          const SizedBox(height: 6),
          Text('设备开机并启动 LP Remote 后会自动上线',
              style: TextStyle(fontSize: 12.5, color: sub)),
          if (total > 0) ...[
            const SizedBox(height: 14),
            TextButton(
              onPressed: () => setState(() => _showAll = true),
              child: Text('查看全部设备（$total 台）'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCard(BuildContext context, Peer peer) {
    return _LpDeviceCard(
      key: ValueKey(peer.id),
      peer: peer,
      displayName: _displayName(peer),
      onTap: () => _connectPeer(peer),
      onDetail: () => _openDetail(peer),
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
      final all = lpVisiblePeers(gFFI.groupModel.peers);
      if (all.isEmpty) {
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
      final online = all.where((e) => e.online).toList(growable: false);
      final offline = all.where((e) => !e.online).toList(growable: false);
      final children = <Widget>[];
      if (_showAll) {
        children.add(_groupHeader(
          context,
          title: '全部设备',
          count: all.length,
          trailingLabel: '在线设备',
          trailingIcon: Icons.wifi_tethering_rounded,
          onTrailing: () => setState(() => _showAll = false),
        ));
        for (final p in online) {
          children.add(_buildCard(context, p));
        }
        for (final p in offline) {
          children.add(_buildCard(context, p));
        }
      } else {
        children.add(_groupHeader(
          context,
          title: '在线设备',
          count: online.length,
          expanded: _onlineExpanded,
          onTitleTap: online.isEmpty
              ? null
              : () => setState(() => _onlineExpanded = !_onlineExpanded),
          trailingLabel: '全部设备',
          trailingIcon: Icons.devices_rounded,
          onTrailing: () => setState(() => _showAll = true),
        ));
        if (online.isEmpty) {
          children.add(_noOnlineCard(context, all.length));
        } else if (_onlineExpanded) {
          for (final p in online) {
            children.add(_buildCard(context, p));
          }
        }
      }
      return ListView(
        padding: widget.padding,
        children: children,
      );
    });
  }
}

class _LpDeviceCard extends StatelessWidget {
  final Peer peer;
  final String displayName;
  final VoidCallback onTap;
  final VoidCallback onDetail;

  const _LpDeviceCard({
    Key? key,
    required this.peer,
    required this.displayName,
    required this.onTap,
    required this.onDetail,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final textColor =
        Theme.of(context).textTheme.titleLarge?.color ?? Colors.black87;
    final sub =
        Theme.of(context).textTheme.bodySmall?.color?.withOpacity(0.62) ??
            Colors.grey;
    final online = peer.online;
    final osColor = lpOsColor(peer.platform);
    return Container(
      margin: EdgeInsets.fromLTRB(isDesktop ? 4 : 12, 0, isDesktop ? 4 : 12, 10),
      decoration: lpGlassDecoration(context, radius: 16),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onLongPress: onDetail,
          onSecondaryTap: onDetail,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Stack(
                  children: [
                    LpDeviceCover(
                      peerId: peer.id,
                      platform: peer.platform,
                      width: 108,
                      height: 72,
                      radius: 12,
                      fallbackIconSize: 26,
                    ),
                    Positioned(
                      left: 6,
                      top: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.52),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: online
                                    ? const Color(0xFF34D399)
                                    : const Color(0xFFB6BCC8),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              online ? '在线' : '离线',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                                height: 1.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.1,
                          height: 1.25,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(lpOsIcon(peer.platform),
                              size: 14, color: osColor),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              formatID(peer.id),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: sub,
                                letterSpacing: 0.5,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 2),
                InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: onDetail,
                  child: SizedBox(
                    width: 38,
                    height: 56,
                    child: Icon(Icons.chevron_right_rounded,
                        size: 22, color: sub.withOpacity(0.65)),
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

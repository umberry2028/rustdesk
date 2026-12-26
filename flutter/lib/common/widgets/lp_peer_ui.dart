import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../consts.dart';
import '../../models/peer_model.dart';
import '../formatter/id_formatter.dart';
import '../lp_device_profile.dart';

/// LP Remote：设备相关的通用 UI 小工具（图标、配色、名称、封面）。
IconData lpOsIcon(String platform) {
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

Color lpOsColor(String platform) {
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

/// 设备显示名：服务端备注 > 本机备注 > peer.alias > 主机名 > 设备 ID。
String lpPeerDisplayName(Peer peer,
    {String serverAlias = '', String localAlias = ''}) {
  if (serverAlias.isNotEmpty) return serverAlias;
  if (localAlias.isNotEmpty) return localAlias;
  if (peer.alias.isNotEmpty) return peer.alias;
  if (peer.hostname.isNotEmpty) return peer.hostname;
  return formatID(peer.id);
}

/// 默认封面渐变色：按设备 ID 稳定取一组。
List<Color> lpCoverColors(String key) {
  const palettes = [
    [Color(0xFF3B82F6), Color(0xFF1D4ED8)],
    [Color(0xFF06B6D4), Color(0xFF0E7490)],
    [Color(0xFF8B5CF6), Color(0xFF5B21B6)],
    [Color(0xFF10B981), Color(0xFF047857)],
    [Color(0xFFF59E0B), Color(0xFFB45309)],
    [Color(0xFFEC4899), Color(0xFF9D174D)],
  ];
  var sum = 0;
  for (final c in key.codeUnits) {
    sum = (sum + c) & 0x7fffffff;
  }
  return palettes[sum % palettes.length];
}

/// 设备封面：有上传的壁纸就显示壁纸，否则显示渐变 + 平台图标。
class LpDeviceCover extends StatefulWidget {
  final String peerId;
  final String platform;
  final double? width;
  final double? height;
  final double radius;
  final BoxFit fit;
  final bool refresh;
  final double fallbackIconSize;

  const LpDeviceCover({
    Key? key,
    required this.peerId,
    required this.platform,
    this.width,
    this.height,
    this.radius = 12,
    this.fit = BoxFit.cover,
    this.refresh = false,
    this.fallbackIconSize = 30,
  }) : super(key: key);

  @override
  State<LpDeviceCover> createState() => _LpDeviceCoverState();
}

class _LpDeviceCoverState extends State<LpDeviceCover> {
  Uint8List? _bytes;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant LpDeviceCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.peerId != widget.peerId || oldWidget.refresh != widget.refresh) {
      _load();
    }
  }

  Future<void> _load() async {
    final id = widget.peerId;
    setState(() => _loading = true);
    final b = await LpCoverCache.load(id, refresh: widget.refresh);
    if (!mounted || id != widget.peerId) return;
    setState(() {
      _bytes = b;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = lpCoverColors(widget.peerId);
    final fallback = Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        lpOsIcon(widget.platform),
        size: widget.fallbackIconSize,
        color: Colors.white.withOpacity(0.9),
      ),
    );
    Widget child;
    if (_bytes != null && _bytes!.isNotEmpty) {
      child = Image.memory(
        _bytes!,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => fallback,
      );
    } else {
      child = fallback;
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            child,
            if (_loading && _bytes == null)
              Container(
                color: Colors.black.withOpacity(0.02),
              ),
          ],
        ),
      ),
    );
  }
}

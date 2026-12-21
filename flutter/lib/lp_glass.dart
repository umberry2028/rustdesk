/// LP Remote - Liquid Glass design system.
///
/// A small, dependency-free set of widgets/helpers implementing an
/// iOS/macOS style frosted-glass ("liquid glass") look:
///  - [LpGlassBackground] : soft mesh-gradient wallpaper with color blobs
///  - [LpGlassPanel]      : real blurred translucent panel (BackdropFilter)
///  - [lpGlassDecoration] : lightweight translucent decoration for plain boxes
library flutter_hbb.lp_glass;

import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Brand palette shared by the glass widgets (light / dark aware).
class LpBrand {
  LpBrand._();

  static const Color blue = Color(0xFF0A84FF);
  static const Color indigo = Color(0xFF5E5CE6);
  static const Color cyan = Color(0xFF32D3F5);
  static const Color violet = Color(0xFF8B5CF6);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static LinearGradient accentGradient(BuildContext context) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isDark(context)
            ? const [Color(0xFF4B9BFF), Color(0xFF6D7BFF)]
            : const [blue, indigo],
      );
}

/// Full-bleed wallpaper: soft multi-color mesh gradient + blurred color blobs.
/// Put it behind a transparent Scaffold/Stack.
class LpGlassBackground extends StatelessWidget {
  final Widget child;

  const LpGlassBackground({Key? key, required this.child}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final dark = LpBrand.isDark(context);
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: dark
                    ? const [
                        Color(0xFF0B1224),
                        Color(0xFF141737),
                        Color(0xFF0A1A22),
                      ]
                    : const [
                        Color(0xFFEAF2FF),
                        Color(0xFFF4F0FF),
                        Color(0xFFE6FAFF),
                      ],
              ),
            ),
          ),
          Positioned(
            top: -140,
            left: -90,
            child: _blob(380, dark ? const Color(0x663B82F6) : const Color(0x667DB8FF)),
          ),
          Positioned(
            top: 40,
            right: -120,
            child: _blob(400, dark ? const Color(0x555E5CE6) : const Color(0x55B79CFF)),
          ),
          Positioned(
            bottom: -160,
            left: 60,
            child: _blob(460, dark ? const Color(0x4032D3F5) : const Color(0x557DE3FF)),
          ),
          Positioned(
            bottom: -60,
            right: -60,
            child: _blob(320, dark ? const Color(0x334B9BFF) : const Color(0x447FD4FF)),
          ),
          child,
        ],
      ),
    );
  }

  Widget _blob(double size, Color color) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withOpacity(0.0)],
            stops: const [0.0, 1.0],
          ),
        ),
      ),
    );
  }
}

/// Frosted-glass panel with real background blur, translucent gradient fill,
/// hairline highlight border and a soft drop shadow.
class LpGlassPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final double blur;
  final double strength;
  final Color? tint;
  final bool shadow;

  const LpGlassPanel({
    Key? key,
    required this.child,
    this.margin,
    this.padding,
    this.radius = 20,
    this.blur = 24,
    this.strength = 1.0,
    this.tint,
    this.shadow = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final dark = LpBrand.isDark(context);
    final top = tint != null
        ? tint!.withOpacity(dark ? 0.38 : 0.72)
        : Colors.white.withOpacity((dark ? 0.10 : 0.62) * strength);
    final bottom = tint != null
        ? tint!.withOpacity(dark ? 0.20 : 0.42)
        : Colors.white.withOpacity((dark ? 0.04 : 0.34) * strength);
    final borderColor = dark
        ? Colors.white.withOpacity(0.16)
        : Colors.white.withOpacity(0.78);
    final borderRadius = BorderRadius.circular(radius);
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: Colors.black.withOpacity(dark ? 0.32 : 0.08),
                  blurRadius: 26,
                  offset: const Offset(0, 10),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [top, bottom],
              ),
              border: Border.all(color: borderColor, width: 1),
            ),
            child: Padding(
              padding: padding ?? EdgeInsets.zero,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Lightweight translucent "glass" BoxDecoration for plain Container/Card
/// widgets that do not need a BackdropFilter.
BoxDecoration lpGlassDecoration(
  BuildContext context, {
  double radius = 16,
  bool shadow = false,
  double strength = 1.0,
  Color? color,
}) {
  final dark = LpBrand.isDark(context);
  final base = color ?? (dark ? const Color(0xFF1B2036) : Colors.white);
  final top = base.withOpacity((dark ? 0.55 : 0.74) * strength);
  final bottom = base.withOpacity((dark ? 0.36 : 0.50) * strength);
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [top, bottom],
    ),
    border: Border.all(
      color: dark ? Colors.white.withOpacity(0.14) : Colors.white.withOpacity(0.68),
      width: 1,
    ),
    boxShadow: shadow
        ? [
            BoxShadow(
              color: Colors.black.withOpacity(dark ? 0.35 : 0.08),
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
          ]
        : null,
  );
}

/// Glass-styled pill button used for primary actions (gradient + glow).
class LpGradientButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final double height;
  final double? width;
  final EdgeInsetsGeometry? margin;

  const LpGradientButton({
    Key? key,
    required this.label,
    this.onTap,
    this.height = 36,
    this.width,
    this.margin,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Container(
      margin: margin,
      height: height,
      width: width,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(height / 2),
        gradient: enabled ? LpBrand.accentGradient(context) : null,
        color: enabled ? null : Colors.grey.withOpacity(0.35),
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: LpBrand.blue.withOpacity(0.38),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(height / 2),
          onTap: onTap,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

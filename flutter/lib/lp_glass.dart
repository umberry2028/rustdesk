/// LP Remote - clean, crisp UI design system (UU-style).
///
/// A small, dependency-free set of widgets/helpers that give the app a
/// clean light look: soft neutral wallpaper, flat white cards with a
/// hairline border, and a solid blue accent.
///  - [LpGlassBackground] : clean neutral wallpaper
///  - [LpGlassPanel]      : flat white card with subtle border/shadow
///  - [lpGlassDecoration] : lightweight card decoration for plain boxes
library flutter_hbb.lp_glass;

import 'package:flutter/material.dart';

/// Brand palette shared by the UI widgets (light / dark aware).
class LpBrand {
  LpBrand._();

  static const Color blue = Color(0xFF2E6BFF);
  static const Color indigo = Color(0xFF5B6BFF);
  static const Color cyan = Color(0xFF31B9E8);
  static const Color violet = Color(0xFF8B5CF6);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static LinearGradient accentGradient(BuildContext context) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isDark(context)
            ? const [Color(0xFF3B78FF), Color(0xFF5B6BFF)]
            : const [blue, indigo],
      );
}

/// Clean wallpaper: a calm, near-white neutral background with a very
/// subtle cool tint. No colorful blobs, no heavy gradients.
class LpGlassBackground extends StatelessWidget {
  final Widget child;

  const LpGlassBackground({Key? key, required this.child}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final dark = LpBrand.isDark(context);
    return ColoredBox(
      color: dark ? const Color(0xFF15181F) : const Color(0xFFF5F7FA),
      child: child,
    );
  }
}

/// A clean, flat card: solid surface, hairline border, soft shadow.
class LpGlassPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final double blur; // kept for API compatibility, ignored
  final double strength; // kept for API compatibility, ignored
  final Color? tint;
  final bool shadow;

  const LpGlassPanel({
    Key? key,
    required this.child,
    this.margin,
    this.padding,
    this.radius = 14,
    this.blur = 0,
    this.strength = 1.0,
    this.tint,
    this.shadow = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final dark = LpBrand.isDark(context);
    final surface = tint ??
        (dark ? const Color(0xFF1E222B) : Colors.white);
    final borderRadius = BorderRadius.circular(radius);
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: borderRadius,
        border: Border.all(
          color: dark
              ? Colors.white.withOpacity(0.06)
              : const Color(0xFFE8ECF2),
          width: 1,
        ),
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: dark
                      ? Colors.black.withOpacity(0.35)
                      : const Color(0xFF1B2A4A).withOpacity(0.06),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Padding(
        padding: padding ?? EdgeInsets.zero,
        child: child,
      ),
    );
  }
}

/// Lightweight clean card decoration for plain Container/Card widgets.
BoxDecoration lpGlassDecoration(
  BuildContext context, {
  double radius = 12,
  bool shadow = false,
  double strength = 1.0,
  Color? color,
}) {
  final dark = LpBrand.isDark(context);
  final base = color ?? (dark ? const Color(0xFF1E222B) : Colors.white);
  return BoxDecoration(
    color: base,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: dark ? Colors.white.withOpacity(0.06) : const Color(0xFFE8ECF2),
      width: 1,
    ),
    boxShadow: shadow
        ? [
            BoxShadow(
              color: dark
                  ? Colors.black.withOpacity(0.35)
                  : const Color(0xFF1B2A4A).withOpacity(0.06),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ]
        : null,
  );
}

/// Solid pill button used for primary actions (UU-style blue).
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
        color: enabled ? null : Colors.grey.shade300,
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: LpBrand.blue.withOpacity(0.22),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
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

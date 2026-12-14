import 'dart:ui';

import 'package:flutter/material.dart';

/// Frosted glass for reel chrome only. Matches the low-end
/// `BackdropFilter` path from liquid_glass_widgets (`GlassQuality.minimal`):
/// no tint, no nested glass, no brand color. Use over the video + dark scrim.
class ReelGlassCircle extends StatelessWidget {
  const ReelGlassCircle({
    super.key,
    required this.child,
    this.onTap,
    this.size = 44,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ReelGlassSurface(
      borderRadius: BorderRadius.circular(size / 2),
      onTap: onTap,
      child: SizedBox(
        width: size,
        height: size,
        child: Center(child: child),
      ),
    );
  }
}

class ReelGlassSurface extends StatelessWidget {
  const ReelGlassSurface({
    super.key,
    required this.child,
    this.onTap,
    this.borderRadius = const BorderRadius.all(Radius.circular(28)),
    this.padding,
  });

  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final content = ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            color: Colors.white.withValues(alpha: 0.16),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.28),
            ),
          ),
          child: padding == null
              ? child
              : Padding(padding: padding!, child: child),
        ),
      ),
    );

    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: borderRadius,
        child: content,
      ),
    );
  }
}

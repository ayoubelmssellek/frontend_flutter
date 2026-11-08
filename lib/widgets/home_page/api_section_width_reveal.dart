import 'package:flutter/material.dart';

/// Simple 0→full width reveal when API-backed home content appears.
/// Do not use on Business Types (instant paint on purpose).
class ApiSectionWidthReveal extends StatefulWidget {
  const ApiSectionWidthReveal({
    super.key,
    required this.visible,
    required this.child,
    this.duration = const Duration(milliseconds: 420),
  });

  final bool visible;
  final Widget child;
  final Duration duration;

  @override
  State<ApiSectionWidthReveal> createState() => _ApiSectionWidthRevealState();
}

class _ApiSectionWidthRevealState extends State<ApiSectionWidthReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _widthFactor;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    _widthFactor = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    if (widget.visible) {
      _controller.value = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.visible) {
          _controller.forward();
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant ApiSectionWidthReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible && !oldWidget.visible) {
      _controller.forward(from: 0);
    } else if (!widget.visible && oldWidget.visible) {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible && !_controller.isAnimating && _controller.value == 0) {
      return const SizedBox.shrink();
    }

    return AnimatedBuilder(
      animation: _widthFactor,
      builder: (context, child) {
        final t = _widthFactor.value.clamp(0.0, 1.0);
        return ClipRect(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: t <= 0 ? 0.0001 : t,
            child: Opacity(
              opacity: t.clamp(0.0, 1.0),
              child: child,
            ),
          ),
        );
      },
      child: widget.child,
    );
  }
}

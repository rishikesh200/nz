import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Lightweight shimmer skeleton matching the app's "glass" UI.
class GlassSkeleton extends StatefulWidget {
  const GlassSkeleton({
    super.key,
    required this.child,
    this.enabled = true,
    this.period = const Duration(milliseconds: 1200),
  });

  final Widget child;
  final bool enabled;
  final Duration period;

  @override
  State<GlassSkeleton> createState() => _GlassSkeletonState();
}

class _GlassSkeletonState extends State<GlassSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: widget.period);
    if (widget.enabled) _ctrl.repeat();
  }

  @override
  void didUpdateWidget(covariant GlassSkeleton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) {
      _ctrl.stop();
    } else if (!_ctrl.isAnimating) {
      _ctrl
        ..duration = widget.period
        ..repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        final t = _ctrl.value; // 0..1
        return ShaderMask(
          shaderCallback: (rect) {
            final w = rect.width;
            final start = (t * 2 - 1) * w;
            final end = start + w;
            return LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: const [
                Color(0x33FFFFFF),
                Color(0x66FFFFFF),
                Color(0x33FFFFFF),
              ],
              stops: const [0.0, 0.5, 1.0],
              transform: _SlideGradientTransform(dx: start),
            ).createShader(rect.shift(Offset(-start, 0)));
          },
          blendMode: BlendMode.srcATop,
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

class _SlideGradientTransform extends GradientTransform {
  const _SlideGradientTransform({required this.dx});
  final double dx;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    return Matrix4.translationValues(dx, 0, 0);
  }
}

class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    required this.height,
    required this.width,
    this.radius = 14,
  });

  final double height;
  final double width;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final r = math.max(0.0, radius);
    return ClipRRect(
      borderRadius: BorderRadius.circular(r),
      child: Container(
        height: height,
        width: width,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.10),
          border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        ),
      ),
    );
  }
}


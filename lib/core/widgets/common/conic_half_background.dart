import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:nyufaz/core/theme/app_gradients.dart';

class ConicHalfBackground extends StatelessWidget {
  const ConicHalfBackground({super.key, this.child, this.sweep});

  final Widget? child;

  /// Conic sweep for both halves; defaults to [AppGradients.angular].
  final SweepGradient? sweep;

  @override
  Widget build(BuildContext context) {
    final gradient = sweep ?? AppGradients.angular;
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        return Stack(
          fit: StackFit.expand,
          children: [
            // Left half
            ClipRect(
              clipper: const _HalfRectClipper(left: true),
              child: SizedBox(
                width: w,
                height: h,
                child: DecoratedBox(
                  decoration: BoxDecoration(gradient: gradient),
                ),
              ),
            ),
            // Right half (mirrored)
            ClipRect(
              clipper: const _HalfRectClipper(left: false),
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.diagonal3Values(-1, 1, 1),
                child: SizedBox(
                  width: w,
                  height: h,
                  child: DecoratedBox(
                    decoration: BoxDecoration(gradient: gradient),
                  ),
                ),
              ),
            ),
            // Center blur strip
            Align(
              alignment: Alignment.center,
              child: ClipRect(
                child: SizedBox(
                  width: 30, // narrow strip for blur
                  height: h,
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                    child: Container(color: Colors.transparent),
                  ),
                ),
              ),
            ),
            child ?? const SizedBox.shrink(),
          ],
        );
      },
    );
  }
}

class _HalfRectClipper extends CustomClipper<Rect> {
  const _HalfRectClipper({required this.left});

  final bool left;

  @override
  Rect getClip(Size size) {
    final half = size.width * 0.5;
    if (left) {
      return Rect.fromLTWH(0, 0, half, size.height);
    }
    return Rect.fromLTWH(half, 0, half, size.height);
  }

  @override
  bool shouldReclip(covariant _HalfRectClipper old) => old.left != left;
}

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nyufaz/core/theme/app_colors.dart';

/// Single circular progress indicator for a skin metric (value %, label, color).
/// Set [circleOnly] true when image already has labels/lines — shows only the ring + %.
/// Set [loop] true to animate the ring from 0 to value repeatedly.
class SkinMetricIndicator extends StatefulWidget {
  const SkinMetricIndicator({
    super.key,
    required this.value,
    required this.label,
    required this.fillColor,
    this.lineAngle,
    this.lineLength,
    this.size = 56,
    this.circleOnly = false,
    this.loop = false,
    this.loopDuration,
    this.loopStartDelay,
    this.loopReverse = false,
  });

  final int value;
  final String label;
  final Color fillColor;
  final double? lineAngle;
  final double? lineLength;
  final double size;
  final bool circleOnly;
  final bool loop;
  final Duration? loopDuration;
  final Duration? loopStartDelay;
  final bool loopReverse;

  @override
  State<SkinMetricIndicator> createState() => _SkinMetricIndicatorState();
}

class _SkinMetricIndicatorState extends State<SkinMetricIndicator>
    with SingleTickerProviderStateMixin {
  bool _disposed = false;

  late final AnimationController _controller;
  late Animation<double> _animation;
  Timer? _startTimer;

  Duration get _duration =>
      widget.loopDuration ?? const Duration(milliseconds: 1500);

  void _createAnimation() {
    final isReverse = widget.loop && widget.loopReverse;
    _animation = Tween<double>(begin: 0, end: isReverse ? 1.0 : widget.value / 100).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
  }

  double _progressFromController() {
    if (!widget.loopReverse) return _animation.value;
    final t = _controller.value;
    final v = widget.value / 100;
    if (t <= 0.5) return v * (t * 2);
    return v * (2 - t * 2);
  }

  @override
  void initState() {
    super.initState();
    final isReverse = widget.loop && widget.loopReverse;
    final duration = isReverse ? Duration(milliseconds: _duration.inMilliseconds * 2) : _duration;
    _controller = AnimationController(vsync: this, duration: duration);
    _createAnimation();
    if (widget.loop) {
      _controller.addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _controller.reset();
          _controller.forward();
        }
      });
      final delay = widget.loopStartDelay ?? Duration.zero;
      if (delay == Duration.zero) {
        _controller.forward();
      } else {
        _startTimer?.cancel();
        _startTimer = Timer(delay, () {
          if (_disposed) return;
          if (widget.loop) _controller.forward();
        });
      }
    }
  }

  @override
  void didUpdateWidget(SkinMetricIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && widget.loop) {
      _createAnimation();
      _controller..reset()..forward();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _startTimer?.cancel();
    _controller.stop();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size.r;
    if (widget.loop) {
      return AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => _buildCircle(context, s, _progressFromController()),
      );
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: widget.value / 100),
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
      builder: (context, progress, _) => _buildCircle(context, s, progress),
    );
  }

  Widget _buildCircle(BuildContext context, double s, double progress) {
    final circle = SizedBox(
      width: s,
      height: s,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(s, s),
            painter: _CircleProgressPainter(
              progress: progress,
              fillColor: widget.fillColor,
              trackColor: AppColors.surface,
              strokeWidth: 5.r,
            ),
          ),
          Text(
            '${(progress * 100).round()}%',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
          ),
        ],
      ),
    );
    if (widget.circleOnly) return circle;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        circle,
        if (widget.lineAngle != null && widget.lineLength != null) ...[
          SizedBox(height: 4.h),
          SizedBox(
            width: widget.lineLength!.w,
            height: 2.h,
            child: CustomPaint(
              painter: _LinePainter(angle: widget.lineAngle!),
            ),
          ),
        ],
        SizedBox(height: 6.h),
        Text(
          widget.label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w500,
              ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _CircleProgressPainter extends CustomPainter {
  _CircleProgressPainter({
    required this.progress,
    required this.fillColor,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color fillColor;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - strokeWidth / 2;
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, trackPaint);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      fillPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _CircleProgressPainter old) =>
      old.progress != progress || old.fillColor != fillColor;
}

class _LinePainter extends CustomPainter {
  _LinePainter({required this.angle});
  final double angle;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.textSecondary
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final center = Offset(size.width / 2, size.height / 2);
    final end = Offset(
      center.dx + (size.width / 2) * math.cos(angle),
      center.dy + (size.width / 2) * math.sin(angle),
    );
    canvas.drawLine(center, end, paint);
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) => old.angle != angle;
}

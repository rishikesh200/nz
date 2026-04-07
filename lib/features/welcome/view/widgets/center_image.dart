import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/features/welcome/view/widgets/skin_metric_indicator.dart';

/// Central image + circular indicators. Used on splash screen.
class CenterImage extends StatelessWidget {
  const CenterImage({super.key});

  static const String _assetPath = 'assets/images/startscreen.png';
  static const double _imageWidth = 480;
  static const double _horizontalPadding = 44;

  static Future<double> _loadImageAspectRatio() async {
    final data = await rootBundle.load(_assetPath);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final ratio = image.width / image.height;
    image.dispose();
    codec.dispose();
    return ratio;
  }

  static final Future<double> _aspectRatioFuture = _loadImageAspectRatio();

  static const List<_MetricData> _metrics = [
    _MetricData(value: 90, label: 'Acne', color: AppColors.accentGreen),
    _MetricData(value: 65, label: 'Dark Circles', color: AppColors.accentYellow),
    _MetricData(value: 30, label: 'Pigmentation', color: AppColors.accentRed),
    _MetricData(value: 45, label: 'Dark Spots', color: AppColors.accentOrange),
    _MetricData(value: 70, label: 'Pores', color: AppColors.accentTeal),
    _MetricData(value: 90, label: 'Wrinkles', color: AppColors.accentGreen),
  ];

  static const List<_Position> _positions = [
    _Position(left: 0.07, top: 0.18),
    _Position(left: 0.02, top: 0.32),
    _Position(left: 0.02, top: 0.48),
    _Position(right: 0.08, top: 0.12),
    _Position(right: 0.15, top: 0.32),
    _Position(right: 0.12, top: 0.47),
  ];

  static const List<_LoopConfig> _loopConfigs = [
    _LoopConfig(durationMs: 1200, delayMs: 0, reverse: false),
    _LoopConfig(durationMs: 1800, delayMs: 400, reverse: true),
    _LoopConfig(durationMs: 1500, delayMs: 200, reverse: false),
    _LoopConfig(durationMs: 1600, delayMs: 600, reverse: true),
    _LoopConfig(durationMs: 1400, delayMs: 100, reverse: false),
    _LoopConfig(durationMs: 1700, delayMs: 350, reverse: true),
  ];

  @override
  Widget build(BuildContext context) {
    final width = _imageWidth.r;
    return FutureBuilder<double>(
      future: _aspectRatioFuture,
      builder: (context, snapshot) {
        final aspectRatio = snapshot.data ?? (440 / 275);
        final height = width / aspectRatio;
        return _buildContent(context, width, height);
      },
    );
  }

  Widget _buildContent(BuildContext context, double width, double height) {
    final padding = _horizontalPadding.r;
    final boxWidth = width + 2 * padding;
    return Center(
      child: SizedBox(
        width: boxWidth,
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16.r),
                child: SizedBox(
                  width: width,
                  height: height,
                  child: Image.asset(
                    _assetPath,
                    fit: BoxFit.cover,
                    cacheWidth: _imageWidth.toInt(),
                    errorBuilder: (context, error, stackTrace) => Container(
                      width: width,
                      height: height,
                      color: AppColors.surface.withValues(alpha: 0.2),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.face_retouching_natural,
                        size: 80.sp,
                        color: AppColors.surface.withValues(alpha: 0.9),
                      ),
                    ),
                  ),
                ),
              ),
            )
                .animate()
                .fadeIn(duration: 400.ms)
                .scale(begin: const Offset(0.95, 0.95), end: const Offset(1, 1), duration: 500.ms),
            ...List.generate(6, (i) {
              final pos = _positions[i];
              final metric = _metrics[i];
              final config = _loopConfigs[i];
              return Positioned(
                left: pos.left != null ? pos.left! * boxWidth : null,
                top: pos.top != null ? pos.top! * height : null,
                right: pos.right != null ? pos.right! * boxWidth : null,
                child: SkinMetricIndicator(
                  value: metric.value,
                  label: metric.label,
                  fillColor: metric.color,
                  circleOnly: true,
                  size: 48,
                  loop: true,
                  loopDuration: Duration(milliseconds: config.durationMs),
                  loopStartDelay: Duration(milliseconds: config.delayMs),
                  loopReverse: config.reverse,
                )
                    .animate()
                    .fadeIn(delay: (150 + i * 80).ms, duration: 400.ms)
                    .scale(begin: const Offset(0.5, 0.5), end: const Offset(1, 1), duration: 400.ms),
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _MetricData {
  const _MetricData({required this.value, required this.label, required this.color});
  final int value;
  final String label;
  final Color color;
}

class _Position {
  const _Position({this.left, this.top, this.right});
  final double? left;
  final double? top;
  final double? right;
}

class _LoopConfig {
  const _LoopConfig({required this.durationMs, required this.delayMs, required this.reverse});
  final int durationMs;
  final int delayMs;
  final bool reverse;
}

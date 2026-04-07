import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nyufaz/core/widgets/common/glass_surface.dart';
import 'package:nyufaz/features/face_analysis/config/skin_condition_config.dart';
import 'package:nyufaz/features/face_analysis/models/face_analysis_result.dart';

/// One metric for the radar chart (name, score 0–100, color).
class RadarMetric {
  const RadarMetric({
    required this.name,
    required this.score,
    required this.originalName,
    required this.color,
  });
  final String name;
  final double score;
  final String originalName;
  final Color color;
}

/// Modern 3D animated spider/radar chart with perspective tilt, neon glow,
/// pulsing selection ring, and smooth data transitions.
///
/// [selectedCondition] highlights that metric's point. Tap to select.
class SkinRadarChart extends StatefulWidget {
  const SkinRadarChart({
    super.key,
    required this.metrics,
    this.selectedCondition,
    this.onMetricSelected,
  });

  final List<RadarMetric> metrics;
  final String? selectedCondition;

  /// Called when user taps a metric (axis/point). Passes originalName or null to clear.
  final void Function(String? originalName)? onMetricSelected;

  static const double size = 430;
  static const double center = size / 2;
  static const double radius = size * 0.30;

  @override
  State<SkinRadarChart> createState() => _SkinRadarChartState();
}

class _SkinRadarChartState extends State<SkinRadarChart>
    with TickerProviderStateMixin {
  // Idle breathing / subtle tilt oscillation
  late final AnimationController _idleController;

  // Selection pulse animation
  late final AnimationController _selectionController;
  late final Animation<double> _pulseScale;
  late final Animation<double> _pulseOpacity;

  // Data score transition animation
  late final AnimationController _dataController;
  List<double> _oldScores = [];
  List<double> _currentScores = [];

  // Entry animation
  late final AnimationController _entryController;

  @override
  void initState() {
    super.initState();

    _idleController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();

    _selectionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _pulseScale = Tween<double>(begin: 1.0, end: 2.2).animate(
      CurvedAnimation(parent: _selectionController, curve: Curves.easeOut),
    );
    _pulseOpacity = Tween<double>(begin: 0.7, end: 0.0).animate(
      CurvedAnimation(parent: _selectionController, curve: Curves.easeOut),
    );

    _dataController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _currentScores = widget.metrics
        .map((m) => m.score.clamp(0.0, 100.0))
        .toList();
    _oldScores = List.filled(_currentScores.length, 0.0);

    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();

    // Animate data from 0 → actual scores on first build
    _dataController.forward();
  }

  @override
  void didUpdateWidget(covariant SkinRadarChart oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Selection changed → pulse ring only. No data re-animation.
    if (oldWidget.selectedCondition != widget.selectedCondition) {
      _selectionController.forward(from: 0);
    }

    // Metrics changed (tab/data change) → animate from 0 → new scores.
    final newScores = widget.metrics
        .map((m) => m.score.clamp(0.0, 100.0))
        .toList();
    if (_scoresChanged(newScores)) {
      _oldScores = List.filled(newScores.length, 0.0);
      _currentScores = newScores;
      _dataController.forward(from: 0);
    }
  }

  bool _scoresChanged(List<double> newScores) {
    if (newScores.length != _currentScores.length) return true;
    for (var i = 0; i < newScores.length; i++) {
      if ((newScores[i] - _currentScores[i]).abs() > 0.01) return true;
    }
    return false;
  }

  @override
  void dispose() {
    _idleController.dispose();
    _selectionController.dispose();
    _dataController.dispose();
    _entryController.dispose();
    super.dispose();
  }

  // ── Hit test: checks data point AND label text area ──────────
  int? _hitTest(Offset localPosition) {
    if (widget.metrics.isEmpty) return null;
    const c = SkinRadarChart.center;
    const r = SkinRadarChart.radius;
    const pointHitR = 32.0; // radius around the data dot
    const labelHitR = 36.0; // radius around the label anchor
    const labelR = r * 1.32; // matches painter's labelR
    int? best;
    double bestD = double.infinity;
    final n = widget.metrics.length;
    for (var i = 0; i < n; i++) {
      final angle = (2 * math.pi * i) / n - math.pi / 2;

      // Data point
      final score = widget.metrics[i].score.clamp(0.0, 100.0);
      final pr = (score / 100) * r;
      final point = Offset(c + pr * math.cos(angle), c + pr * math.sin(angle));
      final dPoint = (localPosition - point).distance;

      // Label anchor (2D approximation — 3D tilt is small)
      final label = Offset(
        c + labelR * math.cos(angle),
        c + labelR * math.sin(angle),
      );
      final dLabel = (localPosition - label).distance;

      final hit = (dPoint < pointHitR || dLabel < labelHitR);
      final d = math.min(dPoint, dLabel);
      if (hit && d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.metrics.isEmpty) return const SizedBox.shrink();

    Widget chart = AnimatedBuilder(
      animation: Listenable.merge([
        _idleController,
        _selectionController,
        _dataController,
        _entryController,
      ]),
      builder: (context, _) {
        // Interpolate scores for smooth transitions
        final t = Curves.easeInOutCubic.transform(_dataController.value);
        final entryT = Curves.easeOutBack.transform(_entryController.value);
        final n = widget.metrics.length;
        final interpScores = List<double>.generate(n, (i) {
          final from = i < _oldScores.length ? _oldScores[i] : 0.0;
          final to = i < _currentScores.length ? _currentScores[i] : 0.0;
          return ui.lerpDouble(from, to, t)! * entryT;
        });

        return CustomPaint(
          size: const Size(SkinRadarChart.size, SkinRadarChart.size),
          painter: _RadarChart3DPainter(
            metrics: widget.metrics,
            interpolatedScores: interpScores,
            selectedCondition: widget.selectedCondition,
            idlePhase: _idleController.value,
            pulseScale: _pulseScale.value,
            pulseOpacity: _pulseOpacity.value,
            entryProgress: entryT,
          ),
        );
      },
    );

    if (widget.onMetricSelected != null) {
      chart = GestureDetector(
        onTapUp: (details) {
          final index = _hitTest(details.localPosition);
          if (index != null) {
            final next =
                widget.selectedCondition == widget.metrics[index].originalName
                ? null
                : widget.metrics[index].originalName;
            widget.onMetricSelected!(next);
          }
        },
        child: chart,
      );
    }

    // Wrap in glass container with darker glass background (no dark circle in painter).
    return GlassSection(
      sigma: 16,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: Container(
              alignment: Alignment.center,
              padding: EdgeInsets.symmetric(horizontal: 60, vertical: 10.h),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20.r),
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withValues(alpha: 0.20),
                    Colors.black.withValues(alpha: 0.18),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
            ),
          ),
          SizedBox(
            width: SkinRadarChart.size,
            height: SkinRadarChart.size,
            child: chart,
          ),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════
// 3D Radar Chart Painter
// ════════════════════════════════════════════════════════════════

class _RadarChart3DPainter extends CustomPainter {
  _RadarChart3DPainter({
    required this.metrics,
    required this.interpolatedScores,
    this.selectedCondition,
    required this.idlePhase,
    required this.pulseScale,
    required this.pulseOpacity,
    required this.entryProgress,
  });

  final List<RadarMetric> metrics;
  final List<double> interpolatedScores;
  final String? selectedCondition;
  final double idlePhase;
  final double pulseScale;
  final double pulseOpacity;
  final double entryProgress;

  static const double _center = SkinRadarChart.center;
  static const double _radius = SkinRadarChart.radius;

  // 3D perspective tilt parameters
  static const double _baseTiltX = 0.22; // Base tilt (radians) ≈ 12°
  static const double _breatheAmplitude = 0.04; // Subtle oscillation ±2°

  double get _tiltX =>
      _baseTiltX + _breatheAmplitude * math.sin(idlePhase * 2 * math.pi);

  /// Apply 3D perspective: tilt around the X-axis then project.
  Offset _project(double x, double y, double z) {
    // Rotate around X axis
    final cosT = math.cos(_tiltX);
    final sinT = math.sin(_tiltX);
    final yRot = y * cosT - z * sinT;
    final zRot = y * sinT + z * cosT;
    // Simple perspective
    const fov = 600.0;
    final scale = fov / (fov + zRot);
    return Offset(_center + x * scale, _center + yRot * scale);
  }

  /// Get 3D radar point at [index] with [valuePercent] 0–100. Z is 0 (flat disc).
  Offset _point3D(int index, int count, double valuePercent) {
    final angle = (2 * math.pi * index) / count - math.pi / 2;
    final r = (valuePercent / 100) * _radius;
    return _project(r * math.cos(angle), r * math.sin(angle), 0);
  }

  /// Build a closed polygon path from 3D-projected points.
  Path _polygonPath(int count, double valuePercent) {
    final path = Path();
    for (var i = 0; i < count; i++) {
      final p = _point3D(i, count, valuePercent);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final n = metrics.length;
    if (n == 0) return;

    // No dark background; chart sits on glass container.
    _drawGridRings(canvas, n);
    _drawAxisLines(canvas, n);
    _drawDataPolygon(canvas, n);
    _drawDataPoints(canvas, n);
    _drawLabels(canvas, n);
  }

  // ── Grid rings (concentric polygons with 3D projection) ─────
  void _drawGridRings(Canvas canvas, int n) {
    const scales = [0.15, 0.3, 0.45, 0.6, 0.75, 0.9, 1.0];
    for (var s = 0; s < scales.length; s++) {
      final scale = scales[s];
      final path = _polygonPath(n, 100 * scale);
      // Make grid rings more visible: higher alpha + slightly thicker stroke
      final alpha = 0.22 + 1 * s;
      final gridPaint = Paint()
        ..color = const ui.Color.fromARGB(
          161,
          136,
          136,
          136,
        ).withValues(alpha: alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      canvas.drawPath(path, gridPaint);
    }
  }

  // ── Axis lines ──────────────────────────────────────────────
  void _drawAxisLines(Canvas canvas, int n) {
    final centerProjected = _project(0, 0, 0);
    for (var i = 0; i < n; i++) {
      final edgeP = _point3D(i, n, 100);
      final axisPaint = Paint()
        ..shader = ui.Gradient.linear(centerProjected, edgeP, [
          // Increase opacity so spider legs are clearly visible
          metrics[i].color.withValues(alpha: 0.35),
          metrics[i].color.withValues(alpha: 0.9),
        ])
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke;
      canvas.drawLine(centerProjected, edgeP, axisPaint);
    }
  }

  // ── Data polygon with neon glow ─────────────────────────────
  void _drawDataPolygon(Canvas canvas, int n) {
    final dataPath = Path();
    for (var i = 0; i < n; i++) {
      final score = i < interpolatedScores.length ? interpolatedScores[i] : 0.0;
      final p = _point3D(i, n, score.clamp(0.0, 100.0));
      if (i == 0) {
        dataPath.moveTo(p.dx, p.dy);
      } else {
        dataPath.lineTo(p.dx, p.dy);
      }
    }
    dataPath.close();

    // Glow layer (wide blurred stroke)
    final glowPaint = Paint()
      ..color = const ui.Color.fromARGB(255, 0, 100, 89).withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    canvas.drawPath(dataPath, glowPaint);

    // Fill with gradient
    final fillPaint = Paint()
      ..shader =
          RadialGradient(
            colors: [
              const Color(0xFF00E5CC).withValues(alpha: 0.20),
              const Color(0xFF389492).withValues(alpha: 0.10),
              const Color(0xFF00BFA5).withValues(alpha: 0.05),
            ],
            stops: const [0.0, 0.5, 1.0],
          ).createShader(
            Rect.fromCircle(center: Offset(_center, _center), radius: _radius),
          )
      ..style = PaintingStyle.fill;
    canvas.drawPath(dataPath, fillPaint);

    // Crisp stroke
    final strokePaint = Paint()
      ..color = const Color(0xFF00E5CC)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(dataPath, strokePaint);
  }

  // ── Data points + selection pulse ───────────────────────────
  void _drawDataPoints(Canvas canvas, int n) {
    for (var i = 0; i < n; i++) {
      final m = metrics[i];
      final score = i < interpolatedScores.length ? interpolatedScores[i] : 0.0;
      final p = _point3D(i, n, score.clamp(0.0, 100.0));
      final isSelected = selectedCondition == m.originalName;

      // Point glow halo
      final haloPaint = Paint()
        ..color = m.color.withValues(alpha: isSelected ? 0.5 : 0.25)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, isSelected ? 10 : 6);
      canvas.drawCircle(p, isSelected ? 10 : 7, haloPaint);

      // Solid point
      final pointPaint = Paint()..color = m.color;
      canvas.drawCircle(p, isSelected ? 6 : 4.5, pointPaint);

      // White center dot
      final centerDot = Paint()..color = Colors.white.withValues(alpha: 0.9);
      canvas.drawCircle(p, isSelected ? 2.5 : 1.8, centerDot);

      // Selection pulse ring
      if (isSelected && pulseOpacity > 0.01) {
        final ringPaint = Paint()
          ..color = m.color.withValues(alpha: pulseOpacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
        canvas.drawCircle(p, 8 * pulseScale, ringPaint);
      }
    }
  }

  // ── Label + score as plain text at each axis tip ────────────
  void _drawLabels(Canvas canvas, int n) {
    for (var i = 0; i < n; i++) {
      final m = metrics[i];
      final score = i < interpolatedScores.length ? interpolatedScores[i] : 0.0;
      final isSelected = selectedCondition == m.originalName;
      final angle = (2 * math.pi * i) / n - math.pi / 2;

      final labelR = _radius * 1.32;
      final anchor = _project(
        labelR * math.cos(angle),
        labelR * math.sin(angle),
        0,
      );

      const innerGap = 2.0;

      // Name line — metric color when selected, muted white otherwise
      final nameTp = TextPainter(
        text: TextSpan(
          text: m.name,
          style: TextStyle(
            color: isSelected ? m.color : Colors.white.withValues(alpha: 0.72),
            fontSize: isSelected ? 12.5 : 13.5,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            letterSpacing: 0.2,
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout();

      // Score line — metric color when selected, bright white otherwise
      final scoreTp = TextPainter(
        text: TextSpan(
          text: '${score.round()}',
          style: TextStyle(
            color: isSelected ? m.color : Colors.white.withValues(alpha: 0.9),
            fontSize: isSelected ? 15.0 : 12.5,
            fontWeight: FontWeight.w800,
            shadows: [
              Shadow(color: m.color.withValues(alpha: 0.55), blurRadius: 4),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout();

      final totalH = nameTp.height + innerGap + scoreTp.height;
      final topY = anchor.dy - totalH / 2;

      nameTp.paint(canvas, Offset(anchor.dx - nameTp.width / 2, topY));
      scoreTp.paint(
        canvas,
        Offset(anchor.dx - scoreTp.width / 2, topY + nameTp.height + innerGap),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RadarChart3DPainter old) => true;
}

/// Builds radar metrics from [skinLabelScores] or [skinConditions] + detections.
/// Uses display names and colors.
List<RadarMetric> buildRadarMetrics({
  Map<String, double>? skinLabelScores,
  Map<String, SkinConditionItem>? skinConditions,
  List<dynamic>? detections,
}) {
  final Map<String, double> scoreMap = {};
  if (skinLabelScores != null && skinLabelScores.isNotEmpty) {
    for (final e in skinLabelScores.entries) {
      scoreMap[e.key] = e.value.clamp(0.0, 100.0);
    }
  } else if (skinConditions != null) {
    const keys = [
      'Hydration',
      'Oxygen',
      'Smoothness',
      'Dullness',
      'Uneven Skintone',
    ];
    const backKeys = [
      'hydration',
      'oxygen',
      'smoothness',
      'dullness',
      'uneven_skintone',
    ];
    for (var i = 0; i < keys.length; i++) {
      final v =
          skinConditions[backKeys[i]]?.score ?? skinConditions[keys[i]]?.score;
      if (v != null) scoreMap[keys[i]] = v.clamp(0.0, 100.0);
    }
  }
  if (scoreMap.isEmpty) return [];
  final sorted = scoreMap.entries.toList()
    ..sort((a, b) => a.value.compareTo(b.value));
  return sorted
      .map(
        (e) => RadarMetric(
          name: getConditionDisplayName(e.key),
          score: e.value,
          originalName: e.key,
          color: getConditionColor(e.key),
        ),
      )
      .toList();
}

// Note: "previous/before" comparison is intentionally not handled here.

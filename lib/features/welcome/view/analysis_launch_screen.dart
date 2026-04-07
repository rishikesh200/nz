// Self-contained "analysis launching" animation screen.
// Shows an interactive orb button in idle state; tap it to trigger the
// loading → contracting → explosion → lightning sequence, then navigates
// to [nextRoute] via GoRouter.
// All colours, painters, and helpers are private to this file.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

// ── palette ─────────────────────────────────────────────────────────────────
const Color _kPink = Color(0xFFFF3F7F);
const Color _kYellow = Color(0xFFFFD700);
const Color _kCyan = Color(0xFF00E5FF);
const Color _kBg = Color(0xFF0E0A1A);

// ── animation phases ─────────────────────────────────────────────────────────
enum _Phase { idle, loading, contracting, exploding, lightning, done }

/// Full-screen animated orb button.
/// Tap the orb to start the sequence; after lightning completes it navigates
/// to [nextRoute].
class AnalysisLaunchScreen extends StatefulWidget {
  final String nextRoute;
  const AnalysisLaunchScreen({super.key, this.nextRoute = '/stylist-login'});

  @override
  State<AnalysisLaunchScreen> createState() => _AnalysisLaunchScreenState();
}

class _AnalysisLaunchScreenState extends State<AnalysisLaunchScreen>
    with TickerProviderStateMixin {
  bool _disposed = false;

  late AnimationController _tick;
  late AnimationController _phase;

  _Phase _currentPhase = _Phase.idle;
  double _progressPct = 0;

  double _arc1Angle = 0;
  double _arc2Angle = pi * 0.7;
  double _arc3Angle = pi * 1.4;

  double _lastTick = 0;

  @override
  void initState() {
    super.initState();
    _tick = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    )..repeat();
    _phase = AnimationController(vsync: this);
    _tick.addListener(_onTick);
  }

  void _onTick() {
    final t = _tick.value;
    final dt = t - _lastTick;
    _lastTick = t;
    if (dt < 0) return;

    final speed = _currentPhase == _Phase.loading
        ? 12.0
        : _currentPhase == _Phase.contracting
        ? 20.0
        : 2.5;
    setState(() {
      _arc1Angle += dt * speed * 0.06;
      _arc2Angle -= dt * speed * 0.09;
      _arc3Angle += dt * speed * 0.12;
    });
  }

  void _onTap() {
    if (_currentPhase != _Phase.idle) return;
    _runSequence();
  }

  Future<void> _runSequence() async {
    // ── LOADING ─ 3 s, counts 0 → 100
    setState(() => _currentPhase = _Phase.loading);
    _phase.duration = const Duration(milliseconds: 3000);
    _phase.reset();
    void progressListener() {
      if (_disposed) return;
      setState(() => _progressPct = _phase.value * 100);
    }
    _phase.addListener(progressListener);
    try {
      await _phase.animateTo(1, curve: Curves.easeInOut);
    } finally {
      _phase.removeListener(progressListener);
    }
    if (_disposed) return;

    // ── CONTRACTING ─ 0.6 s
    setState(() => _currentPhase = _Phase.contracting);
    _phase.duration = const Duration(milliseconds: 600);
    _phase.reset();
    await _phase.animateTo(1, curve: Curves.easeIn);
    if (_disposed) return;

    // ── EXPLOSION ─ 0.9 s
    setState(() => _currentPhase = _Phase.exploding);
    _phase.duration = const Duration(milliseconds: 900);
    _phase.reset();
    await _phase.animateTo(1, curve: Curves.easeOut);
    if (_disposed) return;

    // ── LIGHTNING ─ 1.2 s
    setState(() => _currentPhase = _Phase.lightning);
    _phase.duration = const Duration(milliseconds: 1200);
    _phase.reset();
    await _phase.animateTo(1, curve: Curves.easeInOut);
    if (_disposed) return;

    // ── NAVIGATE ──
    if (mounted) context.go(widget.nextRoute);
  }

  @override
  void dispose() {
    _disposed = true;
    _tick.removeListener(_onTick);
    _tick.stop();
    _tick.dispose();
    _phase.stop();
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final canvas = min(size.width, size.height) * 0.9;

    return Scaffold(
      backgroundColor: _kBg,
      body: Center(
        child: GestureDetector(
          onTap: _onTap,
          behavior: HitTestBehavior.opaque,
          child: SizedBox(
            width: canvas,
            height: canvas,
            child: AnimatedBuilder(
              animation: Listenable.merge([_tick, _phase]),
              builder: (_, __) => CustomPaint(
                size: Size(canvas, canvas),
                painter: _StartPainter(
                  phase: _currentPhase,
                  phaseValue: _phase.value,
                  arc1Angle: _arc1Angle,
                  arc2Angle: _arc2Angle,
                  arc3Angle: _arc3Angle,
                  progressPct: _progressPct,
                  tickValue: _tick.value * 1000,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── painter ──────────────────────────────────────────────────────────────────
class _StartPainter extends CustomPainter {
  final _Phase phase;
  final double phaseValue;
  final double arc1Angle, arc2Angle, arc3Angle;
  final double progressPct;
  final double tickValue;

  const _StartPainter({
    required this.phase,
    required this.phaseValue,
    required this.arc1Angle,
    required this.arc2Angle,
    required this.arc3Angle,
    required this.progressPct,
    required this.tickValue,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final R = size.width / 2;

    switch (phase) {
      case _Phase.idle:
      case _Phase.loading:
        _drawBase(canvas, cx, cy, R);
      case _Phase.contracting:
        _drawContracting(canvas, cx, cy, R, phaseValue);
      case _Phase.exploding:
        _drawExplosion(canvas, cx, cy, R, phaseValue);
      case _Phase.lightning:
        _drawLightning(canvas, cx, cy, R, phaseValue);
      case _Phase.done:
        break;
    }
  }

  // ── idle + loading ────────────────────────────────────────────────────────
  void _drawBase(Canvas canvas, double cx, double cy, double R) {
    _drawBloom(
      canvas,
      cx,
      cy,
      R * 0.92,
      _kPink.withValues(alpha: 0.18),
      R * 0.3,
    );

    _drawArc(
      canvas,
      cx,
      cy,
      radius: R * 0.88,
      startAngle: arc1Angle - pi * 0.15,
      sweepAngle: pi * 1.6,
      color: _kPink,
      strokeWidth: R * 0.055,
      glowWidth: R * 0.09,
    );

    _drawArc(
      canvas,
      cx,
      cy,
      radius: R * 0.72,
      startAngle: arc2Angle,
      sweepAngle: pi * 0.55,
      color: _kYellow,
      strokeWidth: R * 0.048,
      glowWidth: R * 0.07,
    );

    _drawArc(
      canvas,
      cx,
      cy,
      radius: R * 0.72,
      startAngle: arc2Angle + pi * 0.9,
      sweepAngle: pi * 0.6,
      color: _kCyan,
      strokeWidth: R * 0.048,
      glowWidth: R * 0.07,
    );

    _drawArc(
      canvas,
      cx,
      cy,
      radius: R * 0.58,
      startAngle: arc3Angle,
      sweepAngle: pi * 0.3,
      color: const Color(0xFFDD88CC),
      strokeWidth: R * 0.032,
      glowWidth: R * 0.05,
    );

    _drawTicks(canvas, cx, cy, R * 0.64);
    _drawOrb(canvas, cx, cy, R * 0.46);
    _drawGlowRing(canvas, cx, cy, R * 0.46, _kPink, R * 0.018);

    // Center scan frame (rectangles, scanner line, angle corners)
    _drawScanFrame(canvas, cx, cy, R);

    _drawText(
      canvas,
      cx,
      cy,
      label: 'start',
      sub: phase == _Phase.loading ? '${progressPct.round()}%' : '',
      labelSize: R * 0.13,
      subSize: R * 0.09,
    );
  }

  // ── contracting ───────────────────────────────────────────────────────────
  void _drawContracting(
    Canvas canvas,
    double cx,
    double cy,
    double R,
    double t,
  ) {
    final shrink = 1.0 - t * 0.15;
    final fade = 1.0 - t;

    if (fade > 0) {
      _drawArc(
        canvas,
        cx,
        cy,
        radius: R * 0.88 * shrink,
        startAngle: arc1Angle,
        sweepAngle: pi * 1.6 * (1 - t * 0.5),
        color: _kPink.withValues(alpha: fade),
        strokeWidth: R * 0.055,
        glowWidth: R * 0.09,
      );
      _drawArc(
        canvas,
        cx,
        cy,
        radius: R * 0.72 * shrink,
        startAngle: arc2Angle,
        sweepAngle: pi * 0.55,
        color: _kYellow.withValues(alpha: fade),
        strokeWidth: R * 0.048,
        glowWidth: R * 0.07,
      );
      _drawArc(
        canvas,
        cx,
        cy,
        radius: R * 0.72 * shrink,
        startAngle: arc2Angle + pi * 0.9,
        sweepAngle: pi * 0.6,
        color: _kCyan.withValues(alpha: fade),
        strokeWidth: R * 0.048,
        glowWidth: R * 0.07,
      );
    }

    _drawBloom(
      canvas,
      cx,
      cy,
      R * 0.55,
      _kPink.withValues(alpha: 0.15 + t * 0.25),
      R * 0.2,
    );
    _drawOrb(canvas, cx, cy, R * 0.46);
    _drawGlowRing(canvas, cx, cy, R * 0.46, _kPink, R * 0.018);
    _drawText(
      canvas,
      cx,
      cy,
      label: 'start',
      sub: '',
      labelSize: R * 0.13,
      subSize: R * 0.09,
    );
  }

  // ── explosion ─────────────────────────────────────────────────────────────
  void _drawExplosion(Canvas canvas, double cx, double cy, double R, double t) {
    final bloom = t < 0.5 ? t / 0.5 : 1.0 - (t - 0.5) / 0.5;
    _drawBloom(
      canvas,
      cx,
      cy,
      R * 0.7,
      _kPink.withValues(alpha: bloom * 0.7),
      R * 0.35,
    );
    _drawBloom(
      canvas,
      cx,
      cy,
      R * 0.5,
      const Color(0xFFFFAADD).withValues(alpha: bloom * 0.5),
      R * 0.25,
    );

    final rng = Random(42);
    for (int i = 0; i < 8; i++) {
      final angle = (i / 8) * 2 * pi + pi * 0.1;
      final len = R * (0.55 + rng.nextDouble() * 0.35) * t;
      final width = R * (0.012 + rng.nextDouble() * 0.012);
      _drawRay(
        canvas,
        cx,
        cy,
        angle,
        len,
        width,
        Colors.white.withValues(alpha: (1 - t * 0.5) * 0.9),
      );
    }
    for (int i = 0; i < 8; i++) {
      final angle = (i / 8) * 2 * pi + pi * 0.5;
      final len = R * (0.3 + rng.nextDouble() * 0.25) * t;
      _drawRay(
        canvas,
        cx,
        cy,
        angle,
        len,
        R * 0.007,
        _kPink.withValues(alpha: (1 - t * 0.5) * 0.7),
      );
    }

    _drawOrb(canvas, cx, cy, R * 0.46);
    _drawGlowRing(canvas, cx, cy, R * 0.46, Colors.white, R * 0.022);
    _drawText(
      canvas,
      cx,
      cy,
      label: 'start',
      sub: '',
      labelSize: R * 0.13,
      subSize: R * 0.09,
      labelColor: Colors.white,
    );
  }

  // ── lightning ─────────────────────────────────────────────────────────────
  void _drawLightning(Canvas canvas, double cx, double cy, double R, double t) {
    final rng = Random(99);

    _drawBloom(
      canvas,
      cx,
      cy,
      R * 0.65,
      _kPink.withValues(alpha: (1 - t) * 0.5),
      R * 0.3,
    );

    for (int i = 0; i < 12; i++) {
      final angle = (i / 12) * 2 * pi + rng.nextDouble() * 0.4;
      final length = R * (0.35 + rng.nextDouble() * 0.45);
      final alpha = (1 - t * 0.8) * (0.5 + rng.nextDouble() * 0.5);
      _drawLightningBolt(canvas, cx, cy, angle, length, alpha, rng);
    }

    final arcAlpha = ((t - 0.4) / 0.6).clamp(0.0, 1.0);
    if (arcAlpha > 0) {
      _drawArc(
        canvas,
        cx,
        cy,
        radius: R * 0.88,
        startAngle: arc1Angle + pi * 0.3,
        sweepAngle: pi * 1.2 * arcAlpha,
        color: _kPink.withValues(alpha: arcAlpha * 0.85),
        strokeWidth: R * 0.048,
        glowWidth: R * 0.07,
      );
      _drawArc(
        canvas,
        cx,
        cy,
        radius: R * 0.72,
        startAngle: arc2Angle + pi,
        sweepAngle: pi * 0.5 * arcAlpha,
        color: _kCyan.withValues(alpha: arcAlpha),
        strokeWidth: R * 0.042,
        glowWidth: R * 0.06,
      );
      _drawArc(
        canvas,
        cx,
        cy,
        radius: R * 0.75,
        startAngle: arc2Angle + pi * 1.7,
        sweepAngle: pi * 0.45 * arcAlpha,
        color: const Color(0xFFFF8C55).withValues(alpha: arcAlpha),
        strokeWidth: R * 0.042,
        glowWidth: R * 0.06,
      );
    }

    _drawOrb(canvas, cx, cy, R * 0.46);
    _drawGlowRing(canvas, cx, cy, R * 0.46, _kPink, R * 0.02);
    _drawText(
      canvas,
      cx,
      cy,
      label: 'start',
      sub: '',
      labelSize: R * 0.13,
      subSize: R * 0.09,
      labelColor: Colors.white.withValues(alpha: 0.3 + t * 0.5),
    );
  }

  // ── draw helpers ──────────────────────────────────────────────────────────
  void _drawScanFrame(Canvas canvas, double cx, double cy, double R) {
    final frameW = R * 0.95;
    final frameH = R * 1.05;
    final left = cx - frameW / 2;
    final top = cy - frameH / 2;
    final rect = RRect.fromLTRBR(
      left,
      top,
      left + frameW,
      top + frameH,
      Radius.circular(R * 0.08),
    );

    // Outer glassy border
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = R * 0.012
      ..color = Colors.white.withValues(alpha: 0.35);
    canvas.drawRRect(rect, borderPaint);

    // Angle corners similar to concern chips
    final cornerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = R * 0.014
      ..strokeCap = StrokeCap.square
      ..color = _kCyan.withValues(alpha: 0.9);

    final inset = R * 0.03;
    final len = R * 0.10;

    Path cornerPath(Offset a, Offset b, Offset c) => Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy)
      ..lineTo(c.dx, c.dy);

    // Top-left
    canvas.drawPath(
      cornerPath(
        Offset(left + inset, top + inset + len),
        Offset(left + inset, top + inset),
        Offset(left + inset + len, top + inset),
      ),
      cornerPaint,
    );
    // Top-right
    canvas.drawPath(
      cornerPath(
        Offset(left + frameW - inset - len, top + inset),
        Offset(left + frameW - inset, top + inset),
        Offset(left + frameW - inset, top + inset + len),
      ),
      cornerPaint,
    );
    // Bottom-left
    canvas.drawPath(
      cornerPath(
        Offset(left + inset, top + frameH - inset - len),
        Offset(left + inset, top + frameH - inset),
        Offset(left + inset + len, top + frameH - inset),
      ),
      cornerPaint,
    );
    // Bottom-right
    canvas.drawPath(
      cornerPath(
        Offset(left + frameW - inset - len, top + frameH - inset),
        Offset(left + frameW - inset, top + frameH - inset),
        Offset(left + frameW - inset, top + frameH - inset - len),
      ),
      cornerPaint,
    );

    // Scanning line moving vertically inside frame (uses tickValue)
    final t = (tickValue % 1.0);
    final scanY = top + frameH * (0.15 + 0.7 * t);

    final scanPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.transparent,
          _kCyan.withValues(alpha: 0.9),
          Colors.white.withValues(alpha: 0.95),
          _kCyan.withValues(alpha: 0.9),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(left, scanY - 1, frameW, 2))
      ..strokeWidth = 2;

    canvas.drawLine(
      Offset(left, scanY),
      Offset(left + frameW, scanY),
      scanPaint,
    );
  }

  void _drawBloom(
    Canvas canvas,
    double cx,
    double cy,
    double r,
    Color color,
    double blurRadius,
  ) {
    canvas.drawCircle(
      Offset(cx, cy),
      r,
      Paint()
        ..color = color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blurRadius),
    );
  }

  void _drawArc(
    Canvas canvas,
    double cx,
    double cy, {
    required double radius,
    required double startAngle,
    required double sweepAngle,
    required Color color,
    required double strokeWidth,
    required double glowWidth,
  }) {
    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: radius);
    canvas.drawArc(
      rect,
      startAngle,
      sweepAngle,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = glowWidth
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: 0.35)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, glowWidth * 0.6),
    );
    canvas.drawArc(
      rect,
      startAngle,
      sweepAngle,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  void _drawTicks(Canvas canvas, double cx, double cy, double r) {
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (int i = 0; i < 48; i++) {
      final angle = (i / 48) * 2 * pi - pi / 2;
      final major = i % 6 == 0;
      final len = major ? 8.0 : 4.0;
      final x1 = cx + cos(angle) * r;
      final y1 = cy + sin(angle) * r;
      final x2 = cx + cos(angle) * (r + len);
      final y2 = cy + sin(angle) * (r + len);
      paint
        ..strokeWidth = major ? 1.5 : 0.8
        ..color = Colors.white.withValues(alpha: major ? 0.35 : 0.15);
      canvas.drawLine(Offset(x1, y1), Offset(x2, y2), paint);
    }
  }

  void _drawOrb(Canvas canvas, double cx, double cy, double r) {
    final grad = const RadialGradient(
      colors: [
        Color(0xFF8B3FC8),
        Color(0xFF6A1FA0),
        Color(0xFF4A1080),
        Color(0xFF2A0850),
      ],
    ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r));
    canvas.drawCircle(Offset(cx, cy), r, Paint()..shader = grad);
    canvas.drawCircle(
      Offset(cx, cy),
      r * 0.65,
      Paint()
        ..color = const Color(0xFFAA66FF).withValues(alpha: 0.12)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
  }

  void _drawGlowRing(
    Canvas canvas,
    double cx,
    double cy,
    double r,
    Color color,
    double sw,
  ) {
    canvas.drawCircle(
      Offset(cx, cy),
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = sw * 4
        ..color = color.withValues(alpha: 0.3)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, sw * 3),
    );
    canvas.drawCircle(
      Offset(cx, cy),
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = sw
        ..color = Colors.white.withValues(alpha: 0.95),
    );
  }

  void _drawRay(
    Canvas canvas,
    double cx,
    double cy,
    double angle,
    double length,
    double width,
    Color color,
  ) {
    final x2 = cx + cos(angle) * length;
    final y2 = cy + sin(angle) * length;
    canvas.drawLine(
      Offset(cx, cy),
      Offset(x2, y2),
      Paint()
        ..color = color
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, width * 2),
    );
    canvas.drawLine(
      Offset(cx, cy),
      Offset(x2, y2),
      Paint()
        ..color = Colors.white.withValues(alpha: color.a * 0.6)
        ..strokeWidth = width * 0.3
        ..strokeCap = StrokeCap.round,
    );
  }

  void _drawLightningBolt(
    Canvas canvas,
    double cx,
    double cy,
    double angle,
    double length,
    double alpha,
    Random rng,
  ) {
    const segments = 5;
    final path = Path();
    double x = cx, y = cy;
    path.moveTo(x, y);
    for (int i = 0; i < segments; i++) {
      final segLen = length / segments;
      final jitter = (rng.nextDouble() - 0.5) * segLen * 0.7;
      final perpAngle = angle + pi / 2;
      x += cos(angle) * segLen + cos(perpAngle) * jitter;
      y += sin(angle) * segLen + sin(perpAngle) * jitter;
      path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = _kPink.withValues(alpha: alpha * 0.4)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6)
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white.withValues(alpha: alpha * 0.9)
        ..strokeJoin = StrokeJoin.round,
    );
  }

  void _drawText(
    Canvas canvas,
    double cx,
    double cy, {
    required String label,
    required String sub,
    required double labelSize,
    required double subSize,
    Color labelColor = Colors.white,
  }) {
    final lp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: labelColor,
          fontSize: labelSize,
          fontWeight: FontWeight.w700,
          letterSpacing: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    lp.paint(
      canvas,
      Offset(
        cx - lp.width / 2,
        cy - lp.height / 2 - (sub.isEmpty ? 0 : subSize * 0.6),
      ),
    );

    if (sub.isNotEmpty) {
      final sp = TextPainter(
        text: TextSpan(
          text: sub,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.75),
            fontSize: subSize,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      sp.paint(
        canvas,
        Offset(cx - sp.width / 2, cy + lp.height / 2 - subSize * 0.2),
      );
    }
  }

  @override
  bool shouldRepaint(_StartPainter old) => true;
}

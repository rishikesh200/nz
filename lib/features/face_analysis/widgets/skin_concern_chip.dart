import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:nyufaz/core/widgets/common/glass_surface.dart';

// ─────────────────────────────────────────────────────────────
//  SkinConcernChip — reusable widget
//
//  Arguments:
//    label        String         e.g. "Breakouts"
//    percent      int            0–100
//    color        Color          accent color (ring, brackets, glow)
//    isActive     bool           selected state (default false)
//    onTap        VoidCallback?  tap callback
//    size         double         chip width/height base (default 110)
//    borderRadius double         card corner radius  (default 22)
//
//  Example inside a GridView:
//
//    GridView.count(
//      crossAxisCount: 3,
//      mainAxisSpacing: 11,
//      crossAxisSpacing: 11,
//      childAspectRatio: 0.82,
//      shrinkWrap: true,
//      physics: const NeverScrollableScrollPhysics(),
//      children: concerns.map((c) => SkinConcernChip(
//        label: c.label,
//        percent: c.percent,
//        color: c.color,
//        isActive: _activeLabel == c.label,
//        onTap: () => setState(() => _activeLabel = c.label),
//      )).toList(),
//    )
// ─────────────────────────────────────────────────────────────

class SkinConcernChip extends StatefulWidget {
  final String label;
  final int percent;
  final Color color;
  final bool isActive;
  final VoidCallback? onTap;
  final double size;
  final double borderRadius;

  const SkinConcernChip({
    super.key,
    required this.label,
    required this.percent,
    required this.color,
    this.isActive = false,
    this.onTap,
    this.size = 140,
    this.borderRadius = 24,
  });

  @override
  State<SkinConcernChip> createState() => _SkinConcernChipState();
}

class _SkinConcernChipState extends State<SkinConcernChip>
    with TickerProviderStateMixin {
  // Ring draw-on animation
  late final AnimationController _ringCtrl;
  late final Animation<double> _ringAnim;

  // Combined scan sequence controller (scan line + radar + grid)
  late final AnimationController _scanCtrl;
  late final Animation<double> _scanLineAnim;
  late final Animation<double> _radar1Anim;
  late final Animation<double> _radar2Anim;
  late final Animation<double> _gridAnim;

  // Card press bounce
  late final AnimationController _pressCtrl;
  late final Animation<double> _pressAnim;

  // Bracket expand when active
  late final AnimationController _bracketCtrl;
  late final Animation<double> _bracketAnim;

  @override
  void initState() {
    super.initState();

    // ── Ring ──────────────────────────────────────────────────
    _ringCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _ringAnim = CurvedAnimation(
      parent: _ringCtrl,
      curve: const Cubic(0.35, 0.0, 0.15, 1.0),
    );

    // ── Scan sequence (all on one timeline) ───────────────────
    // 0.0 → 1.0 over 900ms
    // scan line:  0.0 → 0.9
    // radar1:     0.0 → 0.8
    // radar2:     0.2 → 1.0
    // grid flash: 0.0 → 0.15 (in), 0.75 → 1.0 (out)
    _scanCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _scanLineAnim = CurvedAnimation(
      parent: _scanCtrl,
      curve: const Interval(0.0, 0.9, curve: Curves.easeInOut),
    );
    _radar1Anim = CurvedAnimation(
      parent: _scanCtrl,
      curve: const Interval(0.0, 0.8, curve: Curves.easeOut),
    );
    _radar2Anim = CurvedAnimation(
      parent: _scanCtrl,
      curve: const Interval(0.2, 1.0, curve: Curves.easeOut),
    );
    _gridAnim = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 15),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 60),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 25),
    ]).animate(_scanCtrl);

    // ── Press bounce ──────────────────────────────────────────
    _pressCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    _pressAnim = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.91), weight: 20),
      TweenSequenceItem(tween: Tween(begin: 0.91, end: 1.07), weight: 35),
      TweenSequenceItem(tween: Tween(begin: 1.07, end: 0.98), weight: 20),
      TweenSequenceItem(tween: Tween(begin: 0.98, end: 1.0), weight: 25),
    ]).animate(CurvedAnimation(parent: _pressCtrl, curve: Curves.easeInOut));

    // ── Bracket expand ────────────────────────────────────────
    _bracketCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _bracketAnim = CurvedAnimation(parent: _bracketCtrl, curve: Curves.easeOut);

    // Draw ring on first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _ringCtrl.forward();
    });

    // If initially active, set bracket to expanded
    if (widget.isActive) _bracketCtrl.value = 1.0;
  }

  @override
  void didUpdateWidget(SkinConcernChip old) {
    super.didUpdateWidget(old);

    if (widget.isActive && !old.isActive) {
      // Became active — run full scan sequence
      _ringCtrl
        ..reset()
        ..forward();
      _scanCtrl
        ..reset()
        ..forward();
      _bracketCtrl.forward();
      _pressCtrl
        ..reset()
        ..forward();
    } else if (!widget.isActive && old.isActive) {
      // Became inactive — collapse brackets
      _bracketCtrl.reverse();
    }
  }

  @override
  void dispose() {
    _ringCtrl.dispose();
    _scanCtrl.dispose();
    _pressCtrl.dispose();
    _bracketCtrl.dispose();
    super.dispose();
  }

  void _handleTap() {
    _pressCtrl
      ..reset()
      ..forward();
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _handleTap,
      child: AnimatedBuilder(
        animation: Listenable.merge([
          _pressAnim,
          _ringAnim,
          _scanCtrl,
          _bracketAnim,
        ]),
        builder: (context, _) {
          return Transform.scale(scale: _pressAnim.value, child: _buildCard());
        },
      ),
    );
  }

  Widget _buildCard() {
    final c = widget.color;
    final active = widget.isActive;

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: GlassSurface(
        padding: EdgeInsets.zero,
        radius: widget.borderRadius,
        child: Stack(
          children: [
            // Active accent border inside glass frame
            if (active)
              Positioned.fill(
                child: IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(widget.borderRadius),
                      border: Border.all(color: c, width: 1.5),
                    ),
                  ),
                ),
              ),
            // ── Glass sheen ───────────────────────────────────
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              bottom: 0,
              child: Align(
                alignment: Alignment.topCenter,
                child: FractionallySizedBox(
                  heightFactor: 0.45,
                  widthFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white.withOpacity(0.13),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // ── Scan grid flash ───────────────────────────────
            if (_scanCtrl.isAnimating)
              Positioned.fill(
                child: Opacity(
                  opacity: _gridAnim.value * 0.9,
                  child: CustomPaint(painter: _GridPainter()),
                ),
              ),

            // ── Scan overlay color tint ───────────────────────
            if (_scanCtrl.isAnimating)
              Positioned.fill(
                child: Opacity(
                  opacity: _gridAnim.value * 0.10,
                  child: ColoredBox(color: c),
                ),
              ),

            // ── Scan line sweep ───────────────────────────────
            if (_scanCtrl.isAnimating)
              Positioned(
                left: 0,
                right: 0,
                top: _scanLineAnim.value * 130 - 2,
                child: _ScanLine(color: c),
              ),

            // ── Main content (centered ring + number + label) ──
            Center(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Ring + radar pings
                    SizedBox(
                      width: 62,
                      height: 62,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (_scanCtrl.isAnimating)
                            _RadarRing(progress: _radar1Anim.value, color: c),
                          if (_scanCtrl.isAnimating)
                            _RadarRing(progress: _radar2Anim.value, color: c),
                          CustomPaint(
                            size: const Size(64, 64),
                            painter: _RingPainter(
                              progress:
                                  _ringAnim.value * (widget.percent / 100),
                              color: c,
                            ),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${widget.percent}',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  height: 1.0,
                                  shadows: active
                                      ? [Shadow(color: c, blurRadius: 10)]
                                      : null,
                                ),
                              ),
                              Text(
                                '%',
                                style: TextStyle(
                                  fontSize: 8,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.white.withOpacity(0.55),
                                  height: 1.2,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      widget.label.toUpperCase(),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      softWrap: true,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.0,
                        color: active ? Colors.black : Colors.black,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Angular brackets ──────────────────────────────
            Positioned.fill(
              child: CustomPaint(
                painter: _BracketPainter(
                  color: c,
                  expandProgress: _bracketAnim.value,
                  isActive: active,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  ANGULAR BRACKETS
// ─────────────────────────────────────────────────────────────

class _BracketPainter extends CustomPainter {
  final Color color;
  final double expandProgress; // 0 = inactive size, 1 = active size
  final bool isActive;

  const _BracketPainter({
    required this.color,
    required this.expandProgress,
    required this.isActive,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Inactive: small + dim.  Active: larger + bright + glow
    final len = 11.0 + expandProgress * 6.0; // 11 → 17
    final stroke = 3.0 + expandProgress * 0.5; // 2.0 → 2.5
    final opacity = 0.38 + expandProgress * 0.62; // 0.38 → 1.0
    const margin = 16.0; // extra padding between border and angle corners

    final basePaint = Paint()
      ..color = color.withOpacity(opacity)
      ..strokeWidth = stroke
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.square;

    // Glow layer — only when transitioning/active
    // if (expandProgress > 0.1) {
    //   final glowPaint = Paint()
    //     ..color = color.withOpacity(0.30 * expandProgress)
    //     ..strokeWidth = stroke + 5
    //     ..style = PaintingStyle.stroke
    //     ..strokeCap = StrokeCap.square
    //     ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    //   _drawBrackets(canvas, size, margin, len, glowPaint);
    // }

    _drawBrackets(canvas, size, margin, len, basePaint);
  }

  void _drawBrackets(
    Canvas canvas,
    Size size,
    double m,
    double len,
    Paint paint,
  ) {
    final w = size.width;
    final h = size.height;

    // top-left
    _corner(canvas, paint, [
      Offset(m, m + len),
      Offset(m, m),
      Offset(m + len, m),
    ]);
    // top-right
    _corner(canvas, paint, [
      Offset(w - m - len, m),
      Offset(w - m, m),
      Offset(w - m, m + len),
    ]);
    // bottom-left
    _corner(canvas, paint, [
      Offset(m, h - m - len),
      Offset(m, h - m),
      Offset(m + len, h - m),
    ]);
    // bottom-right
    _corner(canvas, paint, [
      Offset(w - m - len, h - m),
      Offset(w - m, h - m),
      Offset(w - m, h - m - len),
    ]);
  }

  void _corner(Canvas canvas, Paint paint, List<Offset> pts) {
    final path = Path()
      ..moveTo(pts[0].dx, pts[0].dy)
      ..lineTo(pts[1].dx, pts[1].dy)
      ..lineTo(pts[2].dx, pts[2].dy);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_BracketPainter old) =>
      old.expandProgress != expandProgress ||
      old.isActive != isActive ||
      old.color != color;
}

// ─────────────────────────────────────────────────────────────
//  RING PROGRESS
// ─────────────────────────────────────────────────────────────

class _RingPainter extends CustomPainter {
  final double progress; // 0.0 – 1.0
  final Color color;

  const _RingPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 5.0;
    const start = -math.pi / 2;

    // Track ring
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = color.withOpacity(0.10)
        ..strokeWidth = 7
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );

    if (progress <= 0) return;

    final sweep = math.pi * 2 * progress;

    // Glow arc
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      start,
      sweep,
      false,
      Paint()
        ..color = color.withOpacity(0.38)
        ..strokeWidth = 10
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );

    // Main arc
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      start,
      sweep,
      false,
      Paint()
        ..color = color
        ..strokeWidth = 4.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color;
}

// ─────────────────────────────────────────────────────────────
//  SCAN LINE
// ─────────────────────────────────────────────────────────────

class _ScanLine extends StatelessWidget {
  final Color color;
  const _ScanLine({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 2,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.transparent,
            color.withOpacity(0.85),
            Colors.white.withOpacity(0.95),
            color.withOpacity(0.85),
            Colors.transparent,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.7),
            blurRadius: 8,
            spreadRadius: 2,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  RADAR PING
// ─────────────────────────────────────────────────────────────

class _RadarRing extends StatelessWidget {
  final double progress; // 0 → 1
  final Color color;
  const _RadarRing({required this.progress, required this.color});

  @override
  Widget build(BuildContext context) {
    final ringSize = 20.0 + progress * 50.0;
    final opacity = (1.0 - progress).clamp(0.0, 1.0);
    return Opacity(
      opacity: opacity,
      child: SizedBox(
        width: ringSize,
        height: ringSize,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 1.5),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  GRID OVERLAY
// ─────────────────────────────────────────────────────────────

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.07)
      ..strokeWidth = 0.5;
    const step = 10.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_GridPainter _) => false;
}

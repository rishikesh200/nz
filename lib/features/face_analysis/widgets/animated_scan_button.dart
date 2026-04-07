import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';

import 'package:nyufaz/core/widgets/common/app_gradient_button.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  AnimatedScanButton — reusable widget (same layout API as AppGradientButton)
// ─────────────────────────────────────────────────────────────────────────────
class AnimatedScanButton extends StatefulWidget {
  final String label;
  final IconData icon;
  /// When null, falls back to 18. Pass e.g. Theme.of(context).textTheme.labelLarge?.fontSize.
  final double? fontSize;
  final double? width;
  final double height;
  final VoidCallback? onPressed;
  final List<String> dataBits;
  final Color primaryColor;
  final Color accentColor;
  final BorderRadius? borderRadius;

  /// Same as [AppGradientButton]: full width of parent or fit to content.
  final AppGradientButtonWidth widthMode;

  /// Same as [AppGradientButton]: inner padding around label/icon.
  final EdgeInsets padding;

  /// Same as [AppGradientButton]: minimum height when using [widthMode.fit].
  final double minHeight;

  const AnimatedScanButton({
    super.key,
    required this.label,
    this.icon = Icons.crop_free_rounded,
    this.fontSize,
    this.width,
    this.height = 64,
    this.onPressed,
    this.dataBits = const ['ID:A7X29', 'MATCH:99.8%', 'SEC:5'],
    this.primaryColor = const Color(0xFF923A57),
    this.accentColor = const Color(0xFFFF3F7F),
    this.borderRadius,
    this.widthMode = AppGradientButtonWidth.full,
    this.padding = const EdgeInsets.symmetric(horizontal: 5, vertical: 10),
    this.minHeight = 82,
  });

  @override
  State<AnimatedScanButton> createState() => _AnimatedScanButtonState();
}

class _AnimatedScanButtonState extends State<AnimatedScanButton>
    with TickerProviderStateMixin {
  bool _disposed = false;

  // Shorthands so painters don't need widget references
  Color get _c1 => widget.primaryColor;
  Color get _c2 => widget.accentColor;
  BorderRadius get _br => widget.borderRadius ?? BorderRadius.circular(18);
  double get _fontSize => widget.fontSize ?? 18;

  // ── Controllers ─────────────────────────────────────────────────────────────
  late final AnimationController _scanCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final AnimationController _sonarCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  late final AnimationController _faceCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  late final AnimationController _particleCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  late final AnimationController _rippleCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );

  Timer? _sonarTimer;
  Timer? _faceTimer;

  // ── Scan stripe ─────────────────────────────────────────────────────────────
  late final Animation<double> _scanPos = Tween<double>(
    begin: -0.15,
    end: 1.15,
  ).animate(CurvedAnimation(parent: _scanCtrl, curve: Curves.easeInOut));

  // ── Data bits fade ──────────────────────────────────────────────────────────
  late final Animation<double> _dataBitsAlpha = TweenSequence<double>([
    TweenSequenceItem(tween: ConstantTween(0.0), weight: 33),
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 15),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 22),
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 30),
  ]).animate(_scanCtrl);

  // ── Sonar rings ─────────────────────────────────────────────────────────────
  late final List<Animation<double>> _sonarScales = List.generate(3, (i) {
    final s = i * 0.22;
    return Tween<double>(begin: 1.0, end: 1.7).animate(
      CurvedAnimation(
        parent: _sonarCtrl,
        curve: Interval(s, (s + 0.56).clamp(0, 1), curve: Curves.easeOut),
      ),
    );
  });
  late final List<Animation<double>> _sonarAlphas = List.generate(3, (i) {
    final s = i * 0.22;
    return Tween<double>(begin: 0.9, end: 0.0).animate(
      CurvedAnimation(
        parent: _sonarCtrl,
        curve: Interval(s, (s + 0.65).clamp(0, 1), curve: Curves.easeOut),
      ),
    );
  });

  // ── Face box ─────────────────────────────────────────────────────────────
  late final Animation<double> _faceBoxScale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 1.3,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 30,
    ),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 70),
  ]).animate(_faceCtrl);

  late final Animation<double> _faceBoxAlpha = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 30),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 40),
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 30),
  ]).animate(_faceCtrl);

  late final Animation<double> _faceScanY = Tween<double>(begin: 0.0, end: 1.0)
      .animate(
        CurvedAnimation(
          parent: _faceCtrl,
          curve: const Interval(0.30, 0.90, curve: Curves.easeInOut),
        ),
      );

  late final Animation<double> _faceScanAlpha =
      TweenSequence<double>([
        TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 10),
        TweenSequenceItem(tween: ConstantTween(1.0), weight: 80),
        TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 10),
      ]).animate(
        CurvedAnimation(parent: _faceCtrl, curve: const Interval(0.30, 1.0)),
      );

  // ── Ripple ───────────────────────────────────────────────────────────────
  late final Animation<double> _rippleRadius = Tween<double>(
    begin: 0.0,
    end: 1.0,
  ).animate(CurvedAnimation(parent: _rippleCtrl, curve: Curves.easeOut));
  late final Animation<double> _rippleAlpha = Tween<double>(
    begin: 0.28,
    end: 0.0,
  ).animate(_rippleCtrl);

  // ── Particles ────────────────────────────────────────────────────────────
  List<_Particle> _particles = [];
  final _rng = Random();

  List<Color> get _particleColors => [
    widget.primaryColor,
    widget.accentColor,
    Color.lerp(widget.accentColor, Colors.white, 0.35)!,
    Color.lerp(widget.accentColor, Colors.white, 0.65)!,
    Colors.white,
  ];

  @override
  void dispose() {
    _disposed = true;
    _sonarTimer?.cancel();
    _faceTimer?.cancel();

    _scanCtrl.stop();
    _scanCtrl.dispose();
    _sonarCtrl.stop();
    _sonarCtrl.dispose();
    _faceCtrl.stop();
    _faceCtrl.dispose();
    _particleCtrl.stop();
    _particleCtrl.dispose();
    _rippleCtrl.stop();
    _rippleCtrl.dispose();
    super.dispose();
  }

  // ── Tap handler ──────────────────────────────────────────────────────────
  void _onTap(TapDownDetails _) {
    final colors = _particleColors;
    setState(() {
      _particles = List.generate(
        20,
        (i) => _Particle(
          angle: (i / 20) * 2 * pi,
          distance: 50 + _rng.nextDouble() * 70,
          size: 3 + _rng.nextDouble() * 5,
          color: colors[_rng.nextInt(colors.length)],
        ),
      );
    });

    _rippleCtrl.forward(from: 0);
    _scanCtrl.forward(from: 0).then((_) {
      if (_disposed) return;
      widget.onPressed?.call();
    });
    _particleCtrl.forward(from: 0);
    _sonarTimer?.cancel();
    _sonarTimer = Timer(const Duration(milliseconds: 200), () {
      if (_disposed) return;
      _sonarCtrl.forward(from: 0);
    });
    _faceTimer?.cancel();
    _faceTimer = Timer(const Duration(milliseconds: 400), () {
      if (_disposed) return;
      _faceCtrl.forward(from: 0);
    });
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        _scanCtrl,
        _sonarCtrl,
        _faceCtrl,
        _particleCtrl,
        _rippleCtrl,
      ]),
      builder: (context, _) {
        if (widget.widthMode == AppGradientButtonWidth.fit) {
          return _buildFitLayout();
        }
        return _buildFullLayout();
      },
    );
  }

  Widget _buildFullLayout() {
    const extra = 22.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final btnW = min(
          widget.width ?? 380.0,
          constraints.maxWidth.isFinite
              ? constraints.maxWidth - extra * 2
              : 380.0,
        );
        final btnH = widget.height;
        return GestureDetector(
          onTapDown: _onTap,
          behavior: HitTestBehavior.opaque,
          child: SizedBox(
            width: btnW + extra * 2,
            height: btnH + extra * 2,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                ..._sonarRings(btnW, btnH, extra),
                Positioned(
                  left: extra,
                  top: extra,
                  width: btnW,
                  height: btnH,
                  child: _buildBody(btnW, btnH),
                ),
                Positioned(
                  left: extra - 10,
                  top: extra - 10,
                  width: btnW + 20,
                  height: btnH + 20,
                  child: _buildFaceBox(btnW + 20, btnH + 20),
                ),
                // ..._buildParticles(btnW + extra * 2, btnH + extra * 2),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFitLayout() {
    const extra = 22.0;
    return IntrinsicWidth(
      child: IntrinsicHeight(
        child: GestureDetector(
          onTapDown: _onTap,
          behavior: HitTestBehavior.opaque,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Sizing child: padding + container (gradient + content row)
              Padding(
                padding: const EdgeInsets.all(extra),
                child: Container(
                  constraints: BoxConstraints(minHeight: widget.minHeight),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [_c1, _c2],
                    ),
                    borderRadius: _br,
                    boxShadow: [
                      BoxShadow(
                        color: _c2.withOpacity(0.5),
                        blurRadius: 28,
                        offset: const Offset(0, 8),
                      ),
                      BoxShadow(
                        color: _c1.withOpacity(0.4),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: widget.padding,
                    child: Center(child: _buildContentRow()),
                  ),
                ),
              ),
              // Ripple + scan overlay (same size as container)
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.all(extra),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _RipplePainter(
                            radius: _rippleRadius.value,
                            alpha: _rippleAlpha.value,
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _ScanPainter(
                            pos: _scanPos.value,
                            accentColor: _c2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Data bits
              if (widget.dataBits.isNotEmpty)
                Positioned(
                  left: extra + 8,
                  right: extra + 8,
                  bottom: extra + 4,
                  child: Opacity(
                    opacity: _dataBitsAlpha.value.clamp(0.0, 1.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: widget.dataBits
                          .map(
                            (t) => Text(
                              t,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 7,
                                letterSpacing: 1,
                                color: Colors.white.withOpacity(0.35),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ),
              // Sonar, face box, particles (need size from LayoutBuilder)
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (context, c) {
                    final btnW = c.maxWidth - extra * 2;
                    final btnH = c.maxHeight - extra * 2;
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ..._sonarRings(btnW, btnH, extra),
                        Positioned(
                          left: extra - 10,
                          top: extra - 10,
                          width: btnW + 20,
                          height: btnH + 20,
                          child: _buildFaceBox(btnW + 20, btnH + 20),
                        ),
                        ..._buildParticles(c.maxWidth, c.maxHeight),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Content row (icon + label) used for intrinsic sizing in fit mode.
  Widget _buildContentRow() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(widget.icon, color: Colors.white, size: _fontSize + 5),
        const SizedBox(width: 10),
        Text(
          widget.label,
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: _fontSize,
            letterSpacing: 2,
          ),
        ),
      ],
    );
  }

  // ── Sonar rings ──────────────────────────────────────────────────────────
  List<Widget> _sonarRings(double btnW, double btnH, double extra) =>
      List.generate(3, (i) {
        final scale = _sonarScales[i].value;
        final alpha = (_sonarAlphas[i].value * 0.55).clamp(0.0, 1.0);
        if (alpha <= 0.01) return const SizedBox.shrink();
        return Positioned(
          left: extra,
          top: extra,
          width: btnW,
          height: btnH,
          child: Transform.scale(
            scale: scale,
            child: Opacity(
              opacity: alpha,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: _br,
                  boxShadow: [
                    BoxShadow(
                      color: _c2.withOpacity(0.45),
                      blurRadius: 12 + i * 4.0,
                      spreadRadius: 1.0,
                    ),
                  ],
                  border: Border.all(color: _c2.withOpacity(0.4), width: 1.0),
                ),
              ),
            ),
          ),
        );
      });

  // ── Button body ──────────────────────────────────────────────────────────
  Widget _buildBody(double w, double h) => Container(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [_c1, _c2],
      ),
      borderRadius: _br,
      boxShadow: [
        BoxShadow(
          color: _c2.withOpacity(0.5),
          blurRadius: 28,
          offset: const Offset(0, 8),
        ),
        BoxShadow(
          color: _c1.withOpacity(0.4),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: _br,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _RipplePainter(
                radius: _rippleRadius.value,
                alpha: _rippleAlpha.value,
              ),
            ),
          ),
          Positioned.fill(
            child: CustomPaint(
              painter: _ScanPainter(pos: _scanPos.value, accentColor: _c2),
            ),
          ),
          Center(
            child: Padding(padding: widget.padding, child: _buildContentRow()),
          ),
          if (widget.dataBits.isNotEmpty)
            Positioned(
              bottom: 4,
              left: 8,
              right: 8,
              child: Opacity(
                opacity: _dataBitsAlpha.value.clamp(0.0, 1.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: widget.dataBits
                      .map(
                        (t) => Text(
                          t,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 7,
                            letterSpacing: 1,
                            color: Colors.white.withOpacity(0.35),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  // ── Face box ─────────────────────────────────────────────────────────────
  Widget _buildFaceBox(double w, double h) {
    final alpha = _faceBoxAlpha.value.clamp(0.0, 1.0);
    if (alpha <= 0) return const SizedBox.shrink();
    return Opacity(
      opacity: alpha,
      child: Transform.scale(
        scale: _faceBoxScale.value,
        child: CustomPaint(
          size: Size(w, h),
          painter: _FaceBoxPainter(
            scanY: _faceScanY.value,
            scanAlpha: _faceScanAlpha.value.clamp(0.0, 1.0),
            accentColor: _c2,
          ),
        ),
      ),
    );
  }

  // ── Particles ────────────────────────────────────────────────────────────
  List<Widget> _buildParticles(double w, double h) {
    final t = _particleCtrl.value;
    if (t <= 0 || t >= 1) return const [];
    final cx = w / 2, cy = h / 2;
    return _particles.map((p) {
      final x = cx + cos(p.angle) * p.distance * t;
      final y = cy + sin(p.angle) * p.distance * t;
      final alpha = (1 - t).clamp(0.0, 1.0);
      final sz = p.size * (1 - t * 0.4);
      return Positioned(
        left: x - sz / 2,
        top: y - sz / 2,
        width: sz,
        height: sz,
        child: Opacity(
          opacity: alpha,
          child: Container(
            decoration: BoxDecoration(
              color: p.color,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: p.color, blurRadius: sz * 2)],
            ),
          ),
        ),
      );
    }).toList();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Particle model
// ─────────────────────────────────────────────────────────────────────────────
class _Particle {
  final double angle, distance, size;
  final Color color;
  const _Particle({
    required this.angle,
    required this.distance,
    required this.size,
    required this.color,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
//  CustomPainter: scan stripe  (accentColor injected)
// ─────────────────────────────────────────────────────────────────────────────
class _ScanPainter extends CustomPainter {
  final double pos;
  final Color accentColor;
  const _ScanPainter({required this.pos, required this.accentColor});

  @override
  void paint(Canvas canvas, Size size) {
    final x = pos * size.width;
    const lineW = 60.0, skew = 8.0;
    final path = Path()
      ..moveTo(x - lineW / 2 + skew, 0)
      ..lineTo(x + lineW / 2 + skew, 0)
      ..lineTo(x + lineW / 2 - skew, size.height)
      ..lineTo(x - lineW / 2 - skew, size.height)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.transparent,
            accentColor.withOpacity(0.7),
            Colors.white.withOpacity(0.4),
            Colors.transparent,
          ],
          stops: const [0.0, 0.4, 0.7, 1.0],
        ).createShader(Rect.fromLTWH(x - lineW / 2, 0, lineW, size.height)),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = accentColor.withOpacity(0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
  }

  @override
  bool shouldRepaint(_ScanPainter o) =>
      o.pos != pos || o.accentColor != accentColor;
}

// ─────────────────────────────────────────────────────────────────────────────
//  CustomPainter: ripple
// ─────────────────────────────────────────────────────────────────────────────
class _RipplePainter extends CustomPainter {
  final double radius, alpha;
  const _RipplePainter({required this.radius, required this.alpha});

  @override
  void paint(Canvas canvas, Size size) {
    if (alpha <= 0) return;
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      max(size.width, size.height) * radius,
      Paint()..color = Colors.white.withOpacity(alpha),
    );
  }

  @override
  bool shouldRepaint(_RipplePainter o) =>
      o.radius != radius || o.alpha != alpha;
}

// ─────────────────────────────────────────────────────────────────────────────
//  CustomPainter: face box corners + scan line  (accentColor injected)
// ─────────────────────────────────────────────────────────────────────────────
class _FaceBoxPainter extends CustomPainter {
  final double scanY, scanAlpha;
  final Color accentColor;
  const _FaceBoxPainter({
    required this.scanY,
    required this.scanAlpha,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const cs = 14.0, inset = 6.0;
    final l = inset, t = inset, r = size.width - inset, b = size.height - inset;

    final glow = Paint()
      ..color = accentColor.withOpacity(0.35)
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    final solid = Paint()
      ..color = accentColor
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    void corner(Offset a, Offset mid, Offset c) {
      final p = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(mid.dx, mid.dy)
        ..lineTo(c.dx, c.dy);
      canvas.drawPath(p, glow);
      canvas.drawPath(p, solid);
    }

    corner(Offset(l, t + cs), Offset(l, t), Offset(l + cs, t));
    corner(Offset(r - cs, t), Offset(r, t), Offset(r, t + cs));
    corner(Offset(l, b - cs), Offset(l, b), Offset(l + cs, b));
    corner(Offset(r - cs, b), Offset(r, b), Offset(r, b - cs));

    if (scanAlpha > 0) {
      final y = t + (b - t) * scanY;
      canvas.drawLine(
        Offset(l, y),
        Offset(r, y),
        Paint()
          ..color = accentColor.withOpacity(0.4 * scanAlpha)
          ..strokeWidth = 4
          ..style = PaintingStyle.stroke
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawLine(
        Offset(l, y),
        Offset(r, y),
        Paint()
          ..shader = LinearGradient(
            colors: [
              Colors.transparent,
              accentColor.withOpacity(scanAlpha),
              Colors.transparent,
            ],
          ).createShader(Rect.fromLTWH(l, y, r - l, 1))
          ..strokeWidth = 1.5
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(_FaceBoxPainter o) =>
      o.scanY != scanY ||
      o.scanAlpha != scanAlpha ||
      o.accentColor != accentColor;
}

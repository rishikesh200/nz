import 'dart:math';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';

import 'package:nyufaz/core/theme/app_gradients.dart';

// ─────────────────────────────────────────────
//  Default orb fill (landing API absent)
// ─────────────────────────────────────────────

const _kButtonGradient = AppGradients.button;

// ─────────────────────────────────────────────
//  AnimatedStartButton widget
// ─────────────────────────────────────────────

enum _Phase { idle, loading, burst, shockwave, done }

class AnimatedStartButton extends StatefulWidget {
  final VoidCallback onPressed;
  final double size;

  /// Shown in idle state; use `\n` for a second line (saloon `cta_text` parity).
  final String label;

  /// Saloon `page-setup` shell colors — outer arcs / glows (match conic background).
  final Color ringPrimary;
  final Color ringSecondary;

  /// Saloon `landing-page` `button.*` — center orb. Null → [_kButtonGradient].
  final Color? ctaOrbPrimary;
  final Color? ctaOrbSecondary;

  /// When true and both orb colors set, orb uses vertical linear gradient.
  final bool ctaOrbGradient;

  /// Saloon `button.text_color` / `cta_color`. Null → white.
  final Color? ctaLabelColor;

  const AnimatedStartButton({
    super.key,
    required this.onPressed,
    this.size = 360,
    this.label = 'Start \n Analysis',
    this.ringPrimary = AppGradients.brandConicPrimary,
    this.ringSecondary = AppGradients.brandConicSecondary,
    this.ctaOrbPrimary,
    this.ctaOrbSecondary,
    this.ctaOrbGradient = false,
    this.ctaLabelColor,
  });
  @override
  State<AnimatedStartButton> createState() => _AnimatedStartButtonState();
}

class _AnimatedStartButtonState extends State<AnimatedStartButton>
    with TickerProviderStateMixin {
  bool _disposed = false;
  bool _completionScheduled = false;

  late final Ticker _ticker;

  _Phase _phase = _Phase.idle;
  double _phaseT = 0;
  double _loadPct = 0;

  double _a1 = 0, _a2 = pi * 0.7, _a3 = pi * 1.4, _a4 = pi * 0.3;

  int _lightSeed = 0;
  double _btnScale = 1.0;
  Duration? _lastTime;

  Timer? _hapticLightTimer;
  Timer? _hapticHeavyTimer;
  Timer? _scaleResetTimer;

  late final AudioPlayer _audioPlayer;

  // total animation duration (loading + burst + shockwave)
  static const int _animDurationMs = 1100;

  @override
  void initState() {
    super.initState();
    _audioPlayer = AudioPlayer();
    _audioPlayer.setReleaseMode(ReleaseMode.stop);
    _ticker = createTicker(_onTick)..start();
  }

  void _onTick(Duration elapsed) {
    if (_lastTime == null) {
      _lastTime = elapsed;
      return;
    }
    final dt = (elapsed - _lastTime!).inMicroseconds / 1e6;
    _lastTime = elapsed;
    if (dt <= 0 || dt > 0.1) return;

    setState(() {
      _phaseT += dt;
      _lightSeed++;

      final spd = switch (_phase) {
        _Phase.idle => 2.1,
        _Phase.loading => 4.0 + _loadPct * 7,
        _Phase.burst => 20.0,
        _Phase.shockwave => 16.0,
        _Phase.done => 1.2,
      };
      _a1 += dt * spd * 0.9;
      _a2 -= dt * spd * 1.25;
      _a3 += dt * spd * 1.6;
      _a4 -= dt * spd * 0.7;

      if (_phase == _Phase.loading) {
        _loadPct = (_phaseT / 0.15).clamp(
          0,
          1,
        ); // fast 150ms wind-up instead of 1.4s
        if (_loadPct >= 1) _transition(_Phase.burst);
      }
      if (_phase == _Phase.burst && _phaseT > 0.4) {
        _transition(_Phase.shockwave);
      }
      if (_phase == _Phase.shockwave && _phaseT > 0.55) {
        _transition(_Phase.done);
      }
    });

    if (_phase == _Phase.done) {
      if (_completionScheduled) return;
      _completionScheduled = true;

      // Trigger parent action after the current frame.
      // Keep the button in `done` (label hidden) until navigation happens,
      // so the center "Start Analysis" text never pops back in.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_disposed) return;
        widget.onPressed();
      });

      // After navigation is initiated, allow the button to return to `idle`
      // so if the user goes back to the Welcome screen, the center label
      // is visible again.
      Future<void>.delayed(const Duration(milliseconds: 250), () {
        if (_disposed) return;
        _completionScheduled = false;
        if (!mounted) return;
        _transition(_Phase.idle);
        // No setState needed: _transition only updates painter inputs, and
        // the ticker will repaint immediately on next tick.
      });
    }
  }

  void _transition(_Phase next) {
    _phase = next;
    _phaseT = 0;
  }

  void _onTap() {
    if (_phase != _Phase.idle) return;
    _completionScheduled = false;

    // 🔊 PLAY SOUND
    _audioPlayer.stop(); // reset if already playing
    _audioPlayer.play(AssetSource('sounds/start_sound.mp3'));

    // ⏱ STOP exactly when animation ends
    Future.delayed(const Duration(milliseconds: _animDurationMs), () {
      if (!_disposed) {
        _audioPlayer.stop();
      }
    });

    // ── haptic ──
    HapticFeedback.mediumImpact();

    _hapticLightTimer?.cancel();
    _hapticLightTimer = Timer(const Duration(milliseconds: 80), () {
      if (_disposed) return;
      HapticFeedback.lightImpact();
    });

    _hapticHeavyTimer?.cancel();
    _hapticHeavyTimer = Timer(const Duration(milliseconds: 150), () {
      if (_disposed) return;
      HapticFeedback.heavyImpact();
    });

    setState(() {
      _btnScale = 0.9;
      _phase = _Phase.loading;
      _phaseT = 0;
    });

    _scaleResetTimer?.cancel();
    _scaleResetTimer = Timer(const Duration(milliseconds: 120), () {
      if (_disposed) return;
      setState(() => _btnScale = 1.0);
    });
  }

  @override
  void dispose() {
    _audioPlayer.dispose(); // ✅ add this

    _disposed = true;
    _hapticLightTimer?.cancel();
    _hapticHeavyTimer?.cancel();
    _scaleResetTimer?.cancel();
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _onTap,
      child: AnimatedScale(
        scale: _btnScale,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: SizedBox.square(
          dimension: widget.size,
          child: CustomPaint(
            painter: _BtnPainter(
              phase: _phase,
              phaseT: _phaseT,
              loadPct: _loadPct,
              a1: _a1,
              a2: _a2,
              a3: _a3,
              a4: _a4,
              lightSeed: _lightSeed,
              label: widget.label,
              ringPrimary: widget.ringPrimary,
              ringSecondary: widget.ringSecondary,
              ctaOrbPrimary: widget.ctaOrbPrimary,
              ctaOrbSecondary: widget.ctaOrbSecondary,
              ctaOrbGradient: widget.ctaOrbGradient,
              ctaLabelColor: widget.ctaLabelColor,
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  Painter  (original — untouched)
// ─────────────────────────────────────────────

class _BtnPainter extends CustomPainter {
  final _Phase phase;
  final double phaseT, loadPct;
  final double a1, a2, a3, a4;
  final int lightSeed;
  final String label;
  final Color ringPrimary;
  final Color ringSecondary;
  final Color? ctaOrbPrimary;
  final Color? ctaOrbSecondary;
  final bool ctaOrbGradient;
  final Color? ctaLabelColor;

  _BtnPainter({
    required this.phase,
    required this.phaseT,
    required this.loadPct,
    required this.a1,
    required this.a2,
    required this.a3,
    required this.a4,
    required this.lightSeed,
    required this.label,
    required this.ringPrimary,
    required this.ringSecondary,
    required this.ctaOrbPrimary,
    required this.ctaOrbSecondary,
    required this.ctaOrbGradient,
    required this.ctaLabelColor,
  });

  static const _white = Colors.white;

  Color get _ringMix =>
      Color.lerp(ringPrimary, ringSecondary, 0.45) ?? ringPrimary;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2, cy = size.height / 2;
    final R = size.width / 2;

    _glow(
      canvas,
      cx,
      cy,
      R * 0.85,
      ringPrimary.withOpacity(_glowOpacity),
      R * 0.28,
    );
    _drawArcs(canvas, cx, cy, R);
    _drawTicks(canvas, cx, cy, R * 0.62);
    _drawOrb(canvas, cx, cy, R * 0.44);
    _drawGlowRing(canvas, cx, cy, R * 0.44);
    _drawLabel(canvas, cx, cy, R);
  }

  double get _glowOpacity => switch (phase) {
    _Phase.idle => 0.12 + sin(phaseT * 2.5) * 0.05,
    _Phase.loading => 0.12 + loadPct * 0.22,
    _Phase.burst => 0.55 - phaseT * 0.4,
    _Phase.shockwave => 0.40,
    _Phase.done => 0.10,
  };

  void _drawArcs(Canvas canvas, double cx, double cy, double R) {
    final isActive = phase != _Phase.idle;
    final pinkSweep = isActive ? pi * 1.6 + loadPct * pi * 0.4 : pi * 1.55;
    _arc(
      canvas,
      cx,
      cy,
      r: R * 0.87,
      start: a1,
      sweep: pinkSweep,
      color: ringPrimary,
      sw: R * 0.052,
      glow: R * 0.09,
    );
    _arc(
      canvas,
      cx,
      cy,
      r: R * 0.72,
      start: a2,
      sweep: pi * 0.5,
      color: ringSecondary,
      sw: R * 0.045,
      glow: R * 0.07,
    );
    _arc(
      canvas,
      cx,
      cy,
      r: R * 0.72,
      start: a2 + pi * 0.9,
      sweep: pi * 0.55,
      color: ringPrimary,
      sw: R * 0.045,
      glow: R * 0.07,
    );
    _arc(
      canvas,
      cx,
      cy,
      r: R * 0.58,
      start: a3,
      sweep: pi * 0.28,
      color: _ringMix,
      sw: R * 0.028,
      glow: R * 0.045,
    );
    if (phase == _Phase.loading || phase == _Phase.burst) {
      _arc(
        canvas,
        cx,
        cy,
        r: R * 0.79,
        start: a4,
        sweep: pi * 0.35,
        color: ringSecondary.withValues(alpha: 0.7),
        sw: R * 0.022,
        glow: R * 0.04,
      );
    }
  }

  void _arc(
    Canvas canvas,
    double cx,
    double cy, {
    required double r,
    required double start,
    required double sweep,
    required Color color,
    required double sw,
    required double glow,
  }) {
    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: r);
    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = glow
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: 0.3)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, glow * 0.5),
    );
    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = sw
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  void _drawTicks(Canvas canvas, double cx, double cy, double r) {
    final p = Paint()..strokeCap = StrokeCap.round;
    for (int i = 0; i < 48; i++) {
      final angle = (i / 48) * 2 * pi - pi / 2;
      final major = i % 6 == 0;
      final r2 = r + (major ? 7.0 : 4.0);
      p.strokeWidth = major ? 1.5 : 0.8;
      p.color = _white.withValues(alpha: major ? 0.35 : 0.14);
      canvas.drawLine(
        Offset(cx + cos(angle) * r, cy + sin(angle) * r),
        Offset(cx + cos(angle) * r2, cy + sin(angle) * r2),
        p,
      );
    }
  }

  void _drawOrb(Canvas canvas, double cx, double cy, double r) {
    final orbRect = Rect.fromLTWH(cx - r, cy - r, r * 2, r * 2);
    // ── landing API orb or brand default ──
    if (ctaOrbGradient &&
        ctaOrbPrimary != null &&
        ctaOrbSecondary != null) {
      final baseShader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [ctaOrbPrimary!, ctaOrbSecondary!],
      ).createShader(orbRect);
      canvas.drawCircle(Offset(cx, cy), r, Paint()..shader = baseShader);
    } else if (ctaOrbPrimary != null) {
      canvas.drawCircle(
        Offset(cx, cy),
        r,
        Paint()..color = ctaOrbPrimary!,
      );
    } else if (ctaOrbSecondary != null) {
      canvas.drawCircle(
        Offset(cx, cy),
        r,
        Paint()..color = ctaOrbSecondary!,
      );
    } else {
      final baseShader = _kButtonGradient.createShader(orbRect);
      canvas.drawCircle(Offset(cx, cy), r, Paint()..shader = baseShader);
    }

    // ── dark depth at bottom ──
    final depthGrad = RadialGradient(
      center: const Alignment(0.2, 0.6),
      colors: [Colors.transparent, const Color(0xFF2A0010).withOpacity(0.55)],
    ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r));
    canvas.drawCircle(Offset(cx, cy), r, Paint()..shader = depthGrad);

    // ── glass specular top-left ──
    final specGrad = RadialGradient(
      center: const Alignment(-0.45, -0.50),
      radius: 0.55,
      colors: [Colors.white.withValues(alpha: 0.28), Colors.transparent],
    ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r));
    canvas.drawCircle(
      Offset(cx, cy),
      r,
      Paint()
        ..shader = specGrad
        ..blendMode = BlendMode.screen,
    );

    // ── glass rim arc ──
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: r * 0.97),
      -pi * 0.85,
      pi * 0.6,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.042
        ..color = Colors.white.withOpacity(0.42)
        ..strokeCap = StrokeCap.round
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3),
    );

    // ── neon core pulse ──
    final neonColor = _getNeonColor();
    final neonOpacity = _getNeonOpacity();
    canvas.drawCircle(
      Offset(cx, cy),
      r * 0.6,
      Paint()
        ..color = neonColor.withOpacity(neonOpacity)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.15),
    );

    // ── active phase tint ──
    if (phase != _Phase.idle) {
      final t = (phase == _Phase.loading ? loadPct : 1.0);
      final tint = ctaOrbPrimary ?? ringPrimary;
      canvas.drawCircle(
        Offset(cx, cy),
        r,
        Paint()
          ..color = tint.withOpacity(t * 0.18)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
    }
  }

  Color _getNeonColor() {
    final a = ctaOrbPrimary ?? ringPrimary;
    final b = ctaOrbSecondary ?? ringSecondary;
    final m = Color.lerp(a, b, 0.5) ?? a;
    final neonColors = [a, b, m, const Color(0xFFFFD700)];
    return neonColors[(phaseT * 3).toInt() % neonColors.length];
  }

  double _getNeonOpacity() => switch (phase) {
    _Phase.idle => 0.1 + sin(phaseT * 2) * 0.05,
    _Phase.loading => 0.3 + loadPct * 0.2,
    _Phase.burst => 0.6,
    _Phase.shockwave => 0.5,
    _Phase.done => 0.2,
  };

  void _drawGlowRing(Canvas canvas, double cx, double cy, double r) {
    final ringColor = phase == _Phase.idle ? _white : ringPrimary;
    canvas.drawCircle(
      Offset(cx, cy),
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.06
        ..color = ringColor.withOpacity(0.25)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.05),
    );
    canvas.drawCircle(
      Offset(cx, cy),
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.018
        ..color = _white.withOpacity(0.95),
    );
  }

  void _glow(
    Canvas canvas,
    double cx,
    double cy,
    double r,
    Color color,
    double blur,
  ) {
    canvas.drawCircle(
      Offset(cx, cy),
      r,
      Paint()
        ..color = color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
    );
  }

  void _drawLabel(Canvas canvas, double cx, double cy, double R) {
    final labelAlpha = switch (phase) {
      _Phase.idle => 1.0,
      _Phase.loading => 0.0, // hide text instantly
      _Phase.burst || _Phase.shockwave || _Phase.done => 0.0,
    };

    final displayLabel = label.trim().isEmpty ? 'Start \n Analysis' : label;
    final baseLabel = ctaLabelColor ?? Colors.white;
    final lp = TextPainter(
      text: TextSpan(
        text: displayLabel,
        style: TextStyle(
          color: baseLabel.withValues(alpha: labelAlpha),
          fontSize: R * 0.13,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout();
    // Keep content centered in the button.
    const yOff = 0.0;
    lp.paint(canvas, Offset(cx - lp.width / 2, cy - lp.height / 2 + yOff));

    // The percentage counter was removed per user request for a fast animation.
  }

  @override
  bool shouldRepaint(_BtnPainter o) => true;
}

// ─────────────────────────────────────────────
//  Circular-reveal clipper
//  Grows a circle from [center] until it fills
//  the entire screen (fraction: 0.0 → 1.0).
// ─────────────────────────────────────────────

class _CircularRevealClipper extends CustomClipper<Path> {
  final double fraction;
  final Offset center;

  const _CircularRevealClipper({required this.fraction, required this.center});

  @override
  Path getClip(Size size) {
    final maxRadius = sqrt(
      pow(max(center.dx, size.width - center.dx), 2) +
          pow(max(center.dy, size.height - center.dy), 2),
    );
    return Path()
      ..addOval(Rect.fromCircle(center: center, radius: maxRadius * fraction));
  }

  @override
  bool shouldReclip(_CircularRevealClipper old) =>
      old.fraction != fraction || old.center != center;
}

// ─────────────────────────────────────────────
//  AnimatedStartPage  ← use this in your app
//
//  Navigator.push(context,
//    MaterialPageRoute(builder: (_) =>
//      AnimatedStartPage(nextPage: MyNextScreen())));
// ─────────────────────────────────────────────

class AnimatedStartPage extends StatefulWidget {
  /// The screen to navigate to after the reveal completes.
  final Widget nextPage;

  /// Background colour shown behind the button.
  final Color backgroundColor;

  const AnimatedStartPage({
    super.key,
    required this.nextPage,
    this.backgroundColor = const Color(0xFF0A0A18),
  });

  @override
  State<AnimatedStartPage> createState() => _AnimatedStartPageState();
}

class _AnimatedStartPageState extends State<AnimatedStartPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  /// Position on screen where the reveal circle originates.
  /// We update this once the button is tapped so it starts
  /// from the exact centre of the button.
  Offset _revealOrigin = Offset.zero;
  bool _revealing = false;

  // GlobalKey so we can find the button's screen position
  final _btnKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    );
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeIn);

    _ctrl.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) {
        // Reveal is done — swap to next page with no extra transition
        Navigator.of(context).pushReplacement(
          PageRouteBuilder(
            pageBuilder: (_, __, ___) => widget.nextPage,
            transitionDuration: Duration.zero,
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  // Called by AnimatedStartButton when the burst animation finishes
  void _onButtonDone() {
    if (_revealing || !mounted) return;

    // Find centre of button on screen
    final renderBox = _btnKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox != null) {
      final size = renderBox.size;
      final offset = renderBox.localToGlobal(Offset.zero);
      _revealOrigin = offset + Offset(size.width / 2, size.height / 2);
    } else {
      // Fallback: screen centre
      final screen = MediaQuery.of(context).size;
      _revealOrigin = Offset(screen.width / 2, screen.height / 2);
    }

    setState(() => _revealing = true);
    _ctrl.forward();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: widget.backgroundColor,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ── background ambient glows ──────────────────
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.topLeft,
                  radius: 1.4,
                  colors: [
                    const Color(0xFF55CDDD).withOpacity(0.06),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.bottomRight,
                  radius: 1.2,
                  colors: [
                    const Color(0xFFFF80AA).withOpacity(0.06),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          // ── centred button ────────────────────────────
          Center(
            child: AnimatedStartButton(
              key: _btnKey,
              size: 300,
              onPressed: _onButtonDone,
            ),
          ),

          // ── circular reveal overlay ───────────────────
          // Appears only after the button finishes animating.
          // It expands from the button's centre to cover the
          // whole screen using the button-gradient colour, then
          // NavigatorRoutes to [nextPage].
          if (_revealing)
            AnimatedBuilder(
              animation: _anim,
              builder: (_, __) {
                return ClipPath(
                  clipper: _CircularRevealClipper(
                    fraction: _anim.value,
                    center: _revealOrigin,
                  ),
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFF923A57), Color(0xFFFF3F7F)],
                      ),
                    ),
                    child: const SizedBox.expand(),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

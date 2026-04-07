import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/core/theme/app_gradients.dart';
import 'package:nyufaz/core/theme/app_shadows.dart';

/// Width behavior for the button.
enum AppGradientButtonWidth {
  /// Button expands to fill the available width (full line).
  full,

  /// Button sizes to its content (label + padding).
  fit,
}

/// Primary CTA button: gradient background + Figma box shadows. Use on all pages.
///
/// Pass [iconPath] (e.g. 'assets/images/start_scanner_icon.png') to show an image; built internally.
/// Use [widthMode] to get full-width line or fit-to-content.
///
/// Set [animated] to `true` to enable on-tap effects:
///   • Ripple flash, scan stripe sweep, sonar rings, face-box corners, data-bit ticker.
/// [animationAccentColor] tints all painter effects (defaults to hot-pink matching the gradient).
/// [animationPrimaryColor] is used for the sonar ring border + particle palette.
/// [dataBits] are the monospace strings shown at the bottom during scan (pass [] to hide).
class AppGradientButton extends StatelessWidget {
  const AppGradientButton({
    super.key,
    required this.label,
    this.onPressed,
    this.iconPath,
    this.iconSize = 24,
    this.trailingIcon,
    this.trailingIconSize = 18,
    this.minHeight = 42,
    this.padding = const EdgeInsets.symmetric(horizontal: 5, vertical: 10),
    this.fontSize,
    this.borderRadius = 18,
    this.widthMode = AppGradientButtonWidth.fit,
    // ── Animation ────────────────────────────────────────────────────────────
    this.animated = false,
    this.animationAccentColor = const Color(0xFFFF3F7F),
    this.animationPrimaryColor = const Color(0xFF923A57),
    this.dataBits = const ['ID:A7X29', 'MATCH:99.8%', 'SEC:5'],
  });

  final String label;
  final VoidCallback? onPressed;

  /// Leading image asset path.
  final String? iconPath;
  final double iconSize;

  /// Trailing [IconData] shown after the label.
  final IconData? trailingIcon;
  final double trailingIconSize;

  final double minHeight;
  final double borderRadius;
  final EdgeInsets padding;

  /// Optional font size for the label. When null, uses [Theme] titleMedium.
  final double? fontSize;

  /// [AppGradientButtonWidth.full] = full width of parent; [AppGradientButtonWidth.fit] = wrap content.
  final AppGradientButtonWidth widthMode;

  // ── Animation params ───────────────────────────────────────────────────────

  /// When `true`, on-tap animations play fully before [onPressed] is called.
  /// When `false` (default), the button behaves exactly as before.
  final bool animated;

  /// Accent colour used for all painter effects (scan line, face box, sonar glow).
  final Color animationAccentColor;

  /// Primary colour used for sonar ring border and particle palette.
  final Color animationPrimaryColor;

  /// Monospace strings shown at the bottom during the scan animation.
  /// Pass an empty list to hide completely.
  final List<String> dataBits;

  // ── Static helpers (used by both modes) ───────────────────────────────────

  Widget _buildContent(BuildContext context, {required bool centerContent}) {
    final row = _ButtonRow(
      label: label,
      hasLabel: label.trim().isNotEmpty,
      iconPath: iconPath,
      iconSize: iconSize,
      trailingIcon: trailingIcon,
      trailingIconSize: trailingIconSize,
      fontSize: fontSize,
    );
    return Container(
      constraints: BoxConstraints(minHeight: minHeight.h),
      decoration: BoxDecoration(
        gradient: AppGradients.button,
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: AppShadows.button,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(borderRadius),
          child: Padding(
            padding: padding,
            child: centerContent ? Center(child: row) : row,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // ── Animated path ─────────────────────────────────────────────────────
    if (animated) {
      return _AnimatedGradientButtonBody(config: this);
    }

    // ── Static path (unchanged) ───────────────────────────────────────────
    if (widthMode == AppGradientButtonWidth.fit) {
      return IntrinsicWidth(
        child: _buildContent(context, centerContent: false),
      );
    }
    return _buildContent(context, centerContent: true);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  _AnimatedGradientButtonBody — StatefulWidget that owns all animation state
// ─────────────────────────────────────────────────────────────────────────────

class _AnimatedGradientButtonBody extends StatefulWidget {
  const _AnimatedGradientButtonBody({required this.config});
  final AppGradientButton config;

  @override
  State<_AnimatedGradientButtonBody> createState() =>
      _AnimatedGradientButtonBodyState();
}

class _AnimatedGradientButtonBodyState
    extends State<_AnimatedGradientButtonBody> with TickerProviderStateMixin {
  // Shorthand accessors
  AppGradientButton get _cfg => widget.config;
  Color get _c1 => _cfg.animationPrimaryColor;
  Color get _c2 => _cfg.animationAccentColor;
  BorderRadius get _br => BorderRadius.circular(_cfg.borderRadius);

  // FIX: guard flag — prevents a second tap from firing while the animation
  // is still running and blocks the instant-navigation race condition.
  bool _animating = false;

  // Total animation duration:
  //   _faceCtrl starts after 400 ms delay and runs for 1 400 ms → 1 800 ms total.
  // We wait this long before calling onPressed so the full effect is visible.
  static const Duration _totalAnimDuration = Duration(milliseconds: 1800);

  // ── Controllers ────────────────────────────────────────────────────────────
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

  // ── Scan stripe ────────────────────────────────────────────────────────────
  late final Animation<double> _scanPos = Tween<double>(
    begin: -0.15,
    end: 1.15,
  ).animate(CurvedAnimation(parent: _scanCtrl, curve: Curves.easeInOut));

  // ── Data bits fade ─────────────────────────────────────────────────────────
  late final Animation<double> _dataBitsAlpha = TweenSequence<double>([
    TweenSequenceItem(tween: ConstantTween(0.0), weight: 33),
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 15),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 22),
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 30),
  ]).animate(_scanCtrl);

  // ── Sonar rings ────────────────────────────────────────────────────────────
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

  // ── Face box ───────────────────────────────────────────────────────────────
  late final Animation<double> _faceBoxScale = TweenSequence<double>([
    TweenSequenceItem(
      tween:
          Tween(begin: 1.3, end: 1.0).chain(CurveTween(curve: Curves.easeOut)),
      weight: 30,
    ),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 70),
  ]).animate(_faceCtrl);

  late final Animation<double> _faceBoxAlpha = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 30),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 40),
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 30),
  ]).animate(_faceCtrl);

  late final Animation<double> _faceScanY =
      Tween<double>(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(
          parent: _faceCtrl,
          curve: const Interval(0.30, 0.90, curve: Curves.easeInOut),
        ),
      );

  late final Animation<double> _faceScanAlpha = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 10),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 80),
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 10),
  ]).animate(CurvedAnimation(
    parent: _faceCtrl,
    curve: const Interval(0.30, 1.0),
  ));

  // ── Ripple ─────────────────────────────────────────────────────────────────
  late final Animation<double> _rippleRadius = Tween<double>(
    begin: 0.0,
    end: 1.0,
  ).animate(CurvedAnimation(parent: _rippleCtrl, curve: Curves.easeOut));
  late final Animation<double> _rippleAlpha = Tween<double>(
    begin: 0.28,
    end: 0.0,
  ).animate(_rippleCtrl);

  // ── Particles ──────────────────────────────────────────────────────────────
  List<_GBParticle> _particles = [];
  final _rng = Random();

  List<Color> get _particleColors => [
        _c1,
        _c2,
        Color.lerp(_c2, Colors.white, 0.35)!,
        Color.lerp(_c2, Colors.white, 0.65)!,
        Colors.white,
      ];

  @override
  void dispose() {
    _scanCtrl.dispose();
    _sonarCtrl.dispose();
    _faceCtrl.dispose();
    _particleCtrl.dispose();
    _rippleCtrl.dispose();
    super.dispose();
  }

  // ── Tap handler ────────────────────────────────────────────────────────────
  void _onTap(TapDownDetails _) {
    // FIX: ignore taps that arrive while an animation is already running.
    // Without this guard, every tap during the animation immediately called
    // onPressed again (or raced with the delayed call), causing instant
    // navigation before the animation was visible.
    if (_animating) return;
    _animating = true;

    final colors = _particleColors;
    setState(() {
      _particles = List.generate(
        20,
        (i) => _GBParticle(
          angle: (i / 20) * 2 * pi,
          distance: 50 + _rng.nextDouble() * 70,
          size: 3 + _rng.nextDouble() * 5,
          color: colors[_rng.nextInt(colors.length)],
        ),
      );
    });

    // Start all animations in their original staggered sequence.
    _rippleCtrl.forward(from: 0);
    _scanCtrl.forward(from: 0);
    _particleCtrl.forward(from: 0);
    Future.delayed(const Duration(milliseconds: 200), () {
      if (mounted) _sonarCtrl.forward(from: 0);
    });
    Future.delayed(const Duration(milliseconds: 400), () {
      if (mounted) _faceCtrl.forward(from: 0);
    });

    // FIX: call onPressed AFTER the full animation sequence completes
    // (1 800 ms = 400 ms stagger + 1 400 ms faceCtrl duration) instead of
    // calling it immediately. This ensures the user sees the whole effect
    // before the page transition fires.
    Future.delayed(_totalAnimDuration, () {
      if (!mounted) return;
      _animating = false;
      _cfg.onPressed?.call();
    });
  }

  // ── Build ──────────────────────────────────────────────────────────────────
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
        if (_cfg.widthMode == AppGradientButtonWidth.fit) {
          return _buildFitLayout(context);
        }
        return _buildFullLayout(context);
      },
    );
  }

  // ── Full-width layout ──────────────────────────────────────────────────────
  Widget _buildFullLayout(BuildContext context) {
    const extra = 22.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final btnW = min(
          380.0,
          constraints.maxWidth.isFinite
              ? constraints.maxWidth - extra * 2
              : 380.0,
        );
        final btnH = _cfg.minHeight.clamp(42.0, double.infinity);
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
                  child: _buildBody(context, btnW, btnH),
                ),
                Positioned(
                  left: extra - 10,
                  top: extra - 10,
                  width: btnW + 20,
                  height: btnH + 20,
                  child: _buildFaceBox(btnW + 20, btnH + 20),
                ),
                ..._buildParticles(btnW + extra * 2, btnH + extra * 2),
              ],
            ),
          ),
        );
      },
    );
  }

  // ── Fit-to-content layout ──────────────────────────────────────────────────
  Widget _buildFitLayout(BuildContext context) {
    const extra = 22.0;
    return IntrinsicWidth(
      child: IntrinsicHeight(
        child: GestureDetector(
          onTapDown: _onTap,
          behavior: HitTestBehavior.opaque,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // ── Sizing child: gradient container + content row ──────────
              Padding(
                padding: const EdgeInsets.all(extra),
                child: Container(
                  constraints: BoxConstraints(minHeight: _cfg.minHeight.h),
                  decoration: BoxDecoration(
                    gradient: AppGradients.button,
                    borderRadius: _br,
                    boxShadow: AppShadows.button,
                  ),
                  child: Padding(
                    padding: _cfg.padding,
                    child: Center(child: _buildContentRow(context)),
                  ),
                ),
              ),
              // ── Ripple + scan overlay ───────────────────────────────────
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.all(extra),
                  child: ClipRRect(
                    borderRadius: _br,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _GBRipplePainter(
                              radius: _rippleRadius.value,
                              alpha: _rippleAlpha.value,
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _GBScanPainter(
                              pos: _scanPos.value,
                              accentColor: _c2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // ── Data bits ───────────────────────────────────────────────
              if (_cfg.dataBits.isNotEmpty)
                Positioned(
                  left: extra + 8,
                  right: extra + 8,
                  bottom: extra + 4,
                  child: Opacity(
                    opacity: _dataBitsAlpha.value.clamp(0.0, 1.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: _cfg.dataBits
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
              // ── Sonar, face box, particles ──────────────────────────────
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

  // ── Content row ────────────────────────────────────────────────────────────
  Widget _buildContentRow(BuildContext context) {
    return _ButtonRow(
      label: _cfg.label,
      hasLabel: _cfg.label.trim().isNotEmpty,
      iconPath: _cfg.iconPath,
      iconSize: _cfg.iconSize,
      trailingIcon: _cfg.trailingIcon,
      trailingIconSize: _cfg.trailingIconSize,
      fontSize: _cfg.fontSize,
    );
  }

  // ── Button body (full-width mode) ──────────────────────────────────────────
  Widget _buildBody(BuildContext context, double w, double h) => Container(
        decoration: BoxDecoration(
          gradient: AppGradients.button,
          borderRadius: _br,
          boxShadow: AppShadows.button,
        ),
        child: ClipRRect(
          borderRadius: _br,
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: _cfg.padding,
                  child: Center(child: _buildContentRow(context)),
                ),
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _GBRipplePainter(
                    radius: _rippleRadius.value,
                    alpha: _rippleAlpha.value,
                  ),
                ),
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _GBScanPainter(
                    pos: _scanPos.value,
                    accentColor: _c2,
                  ),
                ),
              ),
              if (_cfg.dataBits.isNotEmpty)
                Positioned(
                  bottom: 4,
                  left: 8,
                  right: 8,
                  child: Opacity(
                    opacity: _dataBitsAlpha.value.clamp(0.0, 1.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: _cfg.dataBits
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

  // ── Sonar rings ────────────────────────────────────────────────────────────
  List<Widget> _sonarRings(double btnW, double btnH, double extra) =>
      List.generate(3, (i) {
        // FIX: _sonarAlphas begin value is 0.9, so at controller value 0.0
        // (before any tap) all three rings would render with ~0.5 opacity,
        // producing a visible glow/shadow on initial screen load.
        // Guard: skip rendering entirely until the animation has actually started.
        if (!_animating && _sonarCtrl.value == 0.0) {
          return const SizedBox.shrink();
        }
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
                  border: Border.all(
                      color: _c2.withOpacity(0.4), width: 1.0),
                ),
              ),
            ),
          ),
        );
      });

  // ── Face box ───────────────────────────────────────────────────────────────
  Widget _buildFaceBox(double w, double h) {
    final alpha = _faceBoxAlpha.value.clamp(0.0, 1.0);
    if (alpha <= 0) return const SizedBox.shrink();
    return Opacity(
      opacity: alpha,
      child: Transform.scale(
        scale: _faceBoxScale.value,
        child: CustomPaint(
          size: Size(w, h),
          painter: _GBFaceBoxPainter(
            scanY: _faceScanY.value,
            scanAlpha: _faceScanAlpha.value.clamp(0.0, 1.0),
            accentColor: _c2,
          ),
        ),
      ),
    );
  }

  // ── Particles ──────────────────────────────────────────────────────────────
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
//  _ButtonRow
// ─────────────────────────────────────────────────────────────────────────────

class _ButtonRow extends StatelessWidget {
  const _ButtonRow({
    required this.label,
    required this.hasLabel,
    required this.iconPath,
    required this.iconSize,
    required this.trailingIcon,
    required this.trailingIconSize,
    required this.fontSize,
  });

  final String label;
  final bool hasLabel;
  final String? iconPath;
  final double iconSize;
  final IconData? trailingIcon;
  final double trailingIconSize;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (iconPath != null && iconPath!.isNotEmpty) ...[
            SizedBox(
              width: iconSize.w,
              height: iconSize.h,
              child: Image.asset(
                iconPath!,
                fit: BoxFit.contain,
                cacheWidth: 32,
                cacheHeight: 32,
                errorBuilder: (_, __, ___) => Icon(
                  Icons.image_not_supported,
                  color: AppColors.surface,
                  size: iconSize.sp,
                ),
              ),
            ),
            if (hasLabel) SizedBox(width: 12.w),
          ],
          if (hasLabel)
            Text(
              label,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppColors.surface,
                    fontWeight: FontWeight.w900,
                    fontSize: fontSize,
                  ),
            ),
          if (trailingIcon != null) ...[
            if (hasLabel) SizedBox(width: 8.w),
            Icon(
              trailingIcon,
              color: AppColors.surface,
              size: trailingIconSize.sp,
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Particle model
// ─────────────────────────────────────────────────────────────────────────────

class _GBParticle {
  final double angle, distance, size;
  final Color color;
  const _GBParticle({
    required this.angle,
    required this.distance,
    required this.size,
    required this.color,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
//  CustomPainter: scan stripe
// ─────────────────────────────────────────────────────────────────────────────

class _GBScanPainter extends CustomPainter {
  final double pos;
  final Color accentColor;
  const _GBScanPainter({required this.pos, required this.accentColor});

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
  bool shouldRepaint(_GBScanPainter o) =>
      o.pos != pos || o.accentColor != accentColor;
}

// ─────────────────────────────────────────────────────────────────────────────
//  CustomPainter: ripple
// ─────────────────────────────────────────────────────────────────────────────

class _GBRipplePainter extends CustomPainter {
  final double radius, alpha;
  const _GBRipplePainter({required this.radius, required this.alpha});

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
  bool shouldRepaint(_GBRipplePainter o) =>
      o.radius != radius || o.alpha != alpha;
}

// ─────────────────────────────────────────────────────────────────────────────
//  CustomPainter: face box corners + scan line
// ─────────────────────────────────────────────────────────────────────────────

class _GBFaceBoxPainter extends CustomPainter {
  final double scanY, scanAlpha;
  final Color accentColor;
  const _GBFaceBoxPainter({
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
  bool shouldRepaint(_GBFaceBoxPainter o) =>
      o.scanY != scanY ||
      o.scanAlpha != scanAlpha ||
      o.accentColor != accentColor;
}
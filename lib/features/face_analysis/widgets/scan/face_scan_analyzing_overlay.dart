import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nyufaz/core/widgets/common/app_gradient_button.dart';

/// Reusable overlay used after capture:
/// - shows captured image (or placeholder)
/// - while [isAnalyzing] draws scan frame + animated scan line + "Analyzing..."
/// - on error shows message + Retake
/// - otherwise shows Retake/Proceed buttons
class FaceScanAnalyzingOverlay extends StatefulWidget {
  const FaceScanAnalyzingOverlay({
    super.key,
    this.imageBytes,
    this.leftImageBytes,
    this.rightImageBytes,
    this.errorMessage,
    required this.isAnalyzing,
    required this.onProceed,
    required this.onRetake,
    this.padding,
    this.borderRadius,
  });

  final Uint8List? imageBytes;
  final Uint8List? leftImageBytes;
  final Uint8List? rightImageBytes;
  final String? errorMessage;
  final bool isAnalyzing;
  final VoidCallback onProceed;
  final VoidCallback onRetake;

  /// Optional layout overrides.
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;

  @override
  State<FaceScanAnalyzingOverlay> createState() =>
      _FaceScanAnalyzingOverlayState();
}

class _FaceScanAnalyzingOverlayState extends State<FaceScanAnalyzingOverlay>
    with TickerProviderStateMixin {
  late AnimationController _scanController;
  late Animation<double> _scanLinePosition;
  late AnimationController _pulseController;

  late final PageController _pageController;
  int _activePageIndex = 1;

  bool get _showThree {
    final frontBytes = widget.imageBytes;
    final leftBytes = widget.leftImageBytes;
    final rightBytes = widget.rightImageBytes;
    return frontBytes != null &&
        frontBytes.isNotEmpty &&
        leftBytes != null &&
        leftBytes.isNotEmpty &&
        rightBytes != null &&
        rightBytes.isNotEmpty;
  }

  @override
  void initState() {
    super.initState();
    _scanController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
    _scanLinePosition = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _scanController, curve: Curves.easeInOut),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    // React-like carousel: show only one preview at a time.
    // We put the "front" capture in the center page (index 1).
    _pageController = PageController(initialPage: _showThree ? 1 : 0);
    _activePageIndex = _pageController.initialPage;
    _pageController.addListener(() {
      if (!_showThree) return;
      final page = _pageController.page;
      if (page == null) return;
      final idx = page.round().clamp(0, 2);
      if (idx != _activePageIndex) setState(() => _activePageIndex = idx);
    });
  }

  @override
  void didUpdateWidget(covariant FaceScanAnalyzingOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);

    // When analysis starts, always focus the center (front) image so the scan
    // animation appears there.
    if (!oldWidget.isAnalyzing && widget.isAnalyzing && _showThree) {
      _activePageIndex = 1;
      _pageController.jumpToPage(1);
    }
  }

  @override
  void dispose() {
    _scanController.stop();
    _scanController.dispose();
    _pulseController.stop();
    _pulseController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  Widget _buildPreviewPage({
    required Uint8List bytes,
    required int pageIndex,
  }) {
    final showScan = widget.isAnalyzing && pageIndex == 1;

    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = constraints.maxWidth * 0.76;
        // Keep a stable preview aspect across devices.
        // Backend already provides cropped JPEGs; using `BoxFit.cover` here
        // would re-crop/zoom them depending on available height.
        final maxCardHeight = constraints.maxHeight * (showScan ? 0.62 : 0.66);
        final desiredAspectRatio = 1.0; // the captures are effectively square
        final cardHeight = math.min(
          cardWidth / desiredAspectRatio,
          maxCardHeight,
        );
        final radius = BorderRadius.circular(16.r);

        Widget imageCard = Container(
          width: cardWidth,
          height: cardHeight,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: radius,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.95),
              width: 2.4,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 18,
                spreadRadius: 1,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13.r),
            child: Image.memory(
              bytes,
              // Show the full already-cropped image (no extra re-cropping).
              fit: BoxFit.contain,
              alignment: Alignment.center,
              cacheWidth: 1100,
              filterQuality: FilterQuality.medium,
            ),
          ),
        );

        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black),
            Center(child: imageCard),
            if (showScan)
              Center(
                child: SizedBox(
                  width: cardWidth,
                  height: cardHeight,
                  child: RepaintBoundary(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16.r),
                            child: Container(color: Colors.black26),
                          ),
                        ),
                        Positioned.fill(
                          child: AnimatedBuilder(
                            animation: Listenable.merge([
                              _scanLinePosition,
                              _pulseController,
                            ]),
                            builder: (context, child) {
                              return CustomPaint(
                                painter: _CapturedScanFramePainter(
                                  progress: _scanLinePosition.value,
                                  pulse: _pulseController.value,
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasError =
        widget.errorMessage != null && widget.errorMessage!.isNotEmpty;
    final frontBytes = widget.imageBytes;
    final leftBytes = widget.leftImageBytes;
    final rightBytes = widget.rightImageBytes;
    final showThree = _showThree;

    return Padding(
      padding: widget.padding ?? EdgeInsets.symmetric(horizontal: 20.w),
      child: ClipRRect(
        borderRadius: widget.borderRadius ?? BorderRadius.circular(20.r),
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedScale(
              scale: 1.0,
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              child: showThree
                  ? (() {
                      final f = frontBytes as Uint8List;
                      final l = leftBytes as Uint8List;
                      final r = rightBytes as Uint8List;
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          PageView(
                            controller: _pageController,
                            physics: const BouncingScrollPhysics(),
                            children: [
                              // left (page 0)
                              _buildPreviewPage(bytes: l, pageIndex: 0),
                              // front / center (page 1)
                              _buildPreviewPage(bytes: f, pageIndex: 1),
                              // right (page 2)
                              _buildPreviewPage(bytes: r, pageIndex: 2),
                            ],
                          ),
                          // Carousel arrows.
                          if (_activePageIndex > 0)
                            Positioned(
                              left: 10.w,
                              top: 0,
                              bottom: 0,
                              child: Center(
                                child: _CarouselArrowButton(
                                  icon: Icons.chevron_left,
                                  onTap: () {
                                    final prev = (_activePageIndex - 1).clamp(0, 2);
                                    _pageController.animateToPage(
                                      prev,
                                      duration: const Duration(milliseconds: 220),
                                      curve: Curves.easeOutCubic,
                                    );
                                  },
                                ),
                              ),
                            ),
                          if (_activePageIndex < 2)
                            Positioned(
                              right: 10.w,
                              top: 0,
                              bottom: 0,
                              child: Center(
                                child: _CarouselArrowButton(
                                  icon: Icons.chevron_right,
                                  onTap: () {
                                    final next = (_activePageIndex + 1).clamp(0, 2);
                                    _pageController.animateToPage(
                                      next,
                                      duration: const Duration(milliseconds: 220),
                                      curve: Curves.easeOutCubic,
                                    );
                                  },
                                ),
                              ),
                            ),
                        ],
                      );
                    })()
                  : (frontBytes != null && frontBytes.isNotEmpty)
                      ? _buildPreviewPage(bytes: frontBytes, pageIndex: 1)
                      : Container(
                          color: Colors.black38,
                          child: Center(
                            child: Icon(
                              Icons.face_retouching_natural,
                              size: 120.sp,
                              color: Colors.white54,
                            ),
                          ),
                        ),
            ),
            // Scan overlay is shown only inside `_buildPreviewPage` for the center
            // preview (pageIndex == 1).
            Positioned(
              bottom: 80.h,
              left: 0,
              right: 0,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hasError) ...[
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 24.w),
                      child: Text(
                        widget.errorMessage!,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Colors.amber.shade200,
                          fontWeight: FontWeight.w600,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    SizedBox(height: 16.h),
                    AppGradientButton(
                      label: 'Retake',
                      onPressed: widget.onRetake,
                      minHeight: 52,
                      borderRadius: 12.r,
                      padding: EdgeInsets.symmetric(
                        horizontal: 40,
                        vertical: 8,
                      ),
                      fontSize: Theme.of(
                        context,
                      ).textTheme.labelLarge?.fontSize,
                      widthMode: AppGradientButtonWidth.fit,
                    ),
                  ] else if (widget.isAnalyzing) ...[
                    AnimatedBuilder(
                      animation: _pulseController,
                      builder: (context, child) {
                        return Opacity(
                          opacity: 0.85 + 0.15 * _pulseController.value,
                          child: Text(
                            'Analyzing...',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        );
                      },
                    ),
                  ] else ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AppGradientButton(
                          label: 'Retake',
                          onPressed: widget.onRetake,
                          minHeight: 48,
                          borderRadius: 12.r,
                          padding: EdgeInsets.symmetric(
                            horizontal: 28.w,
                            vertical: 8.h,
                          ),
                          widthMode: AppGradientButtonWidth.fit,
                        ),
                        SizedBox(width: 16.w),
                        AppGradientButton(
                          label: 'Proceed',
                          onPressed: () async {
                            if (showThree && _activePageIndex != 1) {
                              await _pageController.animateToPage(
                                1,
                                duration: const Duration(milliseconds: 240),
                                curve: Curves.easeOutCubic,
                              );
                              if (!mounted) return;
                              setState(() => _activePageIndex = 1);
                            }
                            widget.onProceed();
                          },
                          minHeight: 48,
                          borderRadius: 12.r,
                          padding: EdgeInsets.symmetric(
                            horizontal: 32.w,
                            vertical: 8.h,
                          ),
                          widthMode: AppGradientButtonWidth.fit,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CarouselArrowButton extends StatelessWidget {
  const _CarouselArrowButton({
    required this.icon,
    required this.onTap,
  });

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.22),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(
            icon,
            color: Colors.white.withValues(alpha: 0.92),
            size: 30,
          ),
        ),
      ),
    );
  }
}

/// Scanner frame for captured face: rounded rectangle, angle corners,
/// soft grid and animated horizontal scan line (similar to concern chips).
class _CapturedScanFramePainter extends CustomPainter {
  _CapturedScanFramePainter({
    required this.progress,
    required this.pulse,
  });

  final double progress; // 0 → 1
  final double pulse; // 0 → 1

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final frameW = w;
    final frameH = h;
    final left = 0.0;
    final top = 0.0;
    final outerRect = RRect.fromLTRBR(
      left,
      top,
      left + frameW,
      top + frameH,
      Radius.circular(math.min(w, h) * 0.06),
    );
    // Inner guide frame for blue corners (separate from outer white border).
    final innerInset = math.min(w, h) * 0.07;
    final innerRect = RRect.fromLTRBR(
      left + innerInset,
      top + innerInset,
      left + frameW - innerInset,
      top + frameH - innerInset,
      Radius.circular(math.min(w, h) * 0.045),
    );

    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..strokeWidth = 1;
    const step = 16.0;
    for (double x = outerRect.left; x <= outerRect.right; x += step) {
      canvas.drawLine(Offset(x, outerRect.top), Offset(x, outerRect.bottom), gridPaint);
    }
    for (double y = outerRect.top; y <= outerRect.bottom; y += step) {
      canvas.drawLine(Offset(outerRect.left, y), Offset(outerRect.right, y), gridPaint);
    }

    final cornerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.square
      ..color = const Color(0xFF22D3EE).withValues(alpha: 0.78 + (0.20 * pulse));

    final len = innerRect.width * (0.11 + (0.02 * pulse));
    final m = 4.0;

    void corner(Offset a, Offset b, Offset c) {
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(c.dx, c.dy);
      canvas.drawPath(path, cornerPaint);
    }

    corner(
      Offset(innerRect.left + m, innerRect.top + m + len),
      Offset(innerRect.left + m, innerRect.top + m),
      Offset(innerRect.left + m + len, innerRect.top + m),
    );
    corner(
      Offset(innerRect.right - m - len, innerRect.top + m),
      Offset(innerRect.right - m, innerRect.top + m),
      Offset(innerRect.right - m, innerRect.top + m + len),
    );
    corner(
      Offset(innerRect.left + m, innerRect.bottom - m - len),
      Offset(innerRect.left + m, innerRect.bottom - m),
      Offset(innerRect.left + m + len, innerRect.bottom - m),
    );
    corner(
      Offset(innerRect.right - m - len, innerRect.bottom - m),
      Offset(innerRect.right - m, innerRect.bottom - m),
      Offset(innerRect.right - m, innerRect.bottom - m - len),
    );

    final t = 0.15 + 0.7 * (0.5 - 0.5 * math.cos(progress * 2 * math.pi));
    final y = innerRect.top + innerRect.height * t;

    final linePaint = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.transparent,
          Colors.cyanAccent.withValues(alpha: 0.85),
          Colors.white.withValues(alpha: 0.95),
          Colors.cyanAccent.withValues(alpha: 0.85),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(innerRect.left, y - 1.5, innerRect.width, 3))
      ..strokeWidth = 3;

    canvas.drawLine(Offset(innerRect.left, y), Offset(innerRect.right, y), linePaint);

    // Particle-like scan sparkle near the scan line.
    final particlePaint = Paint()
      ..color = Colors.cyanAccent.withValues(alpha: 0.75)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2);
    const count = 12;
    for (int i = 0; i < count; i++) {
      final phase = (progress + i * 0.137) % 1.0;
      final x = innerRect.left + innerRect.width * phase;
      final drift = math.sin((progress * 2 * math.pi) + i) * 4.0;
      final py = (y + drift).clamp(innerRect.top + 6, innerRect.bottom - 6);
      final r = 0.9 + (i % 3) * 0.35;
      canvas.drawCircle(Offset(x, py), r, particlePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _CapturedScanFramePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.pulse != pulse;
}


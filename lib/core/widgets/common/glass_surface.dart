import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/core/theme/app_gradients.dart';

/// ===============================
/// GLASS SURFACE (Base Layer)
/// ===============================
class GlassSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final double sigma;
  final double startWhiteAlpha;
  final double endWhiteAlpha;

  const GlassSurface({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 20,
    this.sigma = 20,
    this.startWhiteAlpha = 0.28,
    this.endWhiteAlpha = 0.16,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        children: [
          // ── TESTING: simple fill, no BackdropFilter ──────────────────────
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.white.withValues(alpha: startWhiteAlpha),
                    Colors.white.withValues(alpha: endWhiteAlpha),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(radius),
              ),
            ),
          ),
          // ── ORIGINAL (BackdropFilter blur) — uncomment to restore ────────
          // Positioned.fill(
          //   child: BackdropFilter(
          //     filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          //     child: Container(
          //       decoration: BoxDecoration(
          //         gradient: LinearGradient(
          //           colors: [
          //             Colors.white.withValues(alpha: 0.2),
          //             Colors.white.withValues(alpha: 0.05),
          //           ],
          //           begin: Alignment.topLeft,
          //           end: Alignment.bottomRight,
          //         ),
          //         borderRadius: BorderRadius.circular(radius),
          //       ),
          //     ),
          //   ),
          // ),

          /// Custom Border with Alternate Corner Fade
          Positioned.fill(
            child: CustomPaint(painter: GlassBorderPainter(radius: radius)),
          ),

          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

/// ===============================
/// BORDER PAINTER
/// Alternate fade on:
/// - Top Right
/// - Bottom Left
/// ===============================
//
// class GlassBorderPainter extends CustomPainter {
//   final double radius;

//   GlassBorderPainter({required this.radius});

//   @override
//   void paint(Canvas canvas, Size size) {
//     final W = size.width;
//     final H = size.height;
//     final R = radius;

//     final strokeWidth = 2.0;

//     void drawSide({
//       required Offset from,
//       required Offset to,
//       required Color startColor,
//       required Color endColor,
//     }) {
//       final paint = Paint()
//         ..style = PaintingStyle.stroke
//         ..strokeWidth = strokeWidth
//         ..shader = LinearGradient(
//           colors: [startColor, endColor],
//         ).createShader(Rect.fromPoints(from, to));

//       canvas.drawLine(from, to, paint);
//     }

//     final visible = Colors.white.withOpacity(0.9);
//     final hidden = Colors.white.withOpacity(0.0);

//     // ── Top edge: left→right (visible)
//     drawSide(
//       from: Offset(R, 0),
//       to: Offset(W - R, 0),
//       startColor: visible,
//       endColor: visible,
//     );

//     // ── Bottom edge: left→right (visible)
//     drawSide(
//       from: Offset(R, H),
//       to: Offset(W - R, H),
//       startColor: visible,
//       endColor: visible,
//     );

//     // ── Left edge: top→bottom (visible)
//     drawSide(
//       from: Offset(0, R),
//       to: Offset(0, H - R),
//       startColor: visible,
//       endColor: visible,
//     );

//     // ── Right edge: top→bottom (visible)
//     drawSide(
//       from: Offset(W, R),
//       to: Offset(W, H - R),
//       startColor: visible,
//       endColor: visible,
//     );

//     // ── TOP-LEFT corner: visible
//     _drawCornerArc(
//       canvas,
//       Offset(R, R),
//       R,
//       pi,
//       pi / 2,
//       visible,
//       visible,
//       strokeWidth,
//     );

//     // ── BOTTOM-RIGHT corner: visible
//     _drawCornerArc(
//       canvas,
//       Offset(W - R, H - R),
//       R,
//       0,
//       pi / 2,
//       visible,
//       visible,
//       strokeWidth,
//     );

//     // ── TOP-RIGHT corner: FADE OUT
//     _drawCornerArc(
//       canvas,
//       Offset(W - R, R),
//       R,
//       -pi / 2,
//       pi / 2,
//       visible,
//       hidden,
//       strokeWidth,
//     );

//     // ── BOTTOM-LEFT corner: FADE OUT
//     _drawCornerArc(
//       canvas,
//       Offset(R, H - R),
//       R,
//       pi / 2,
//       pi / 2,
//       visible,
//       hidden,
//       strokeWidth,
//     );
//   }

//   void _drawCornerArc(
//     Canvas canvas,
//     Offset center,
//     double radius,
//     double startAngle,
//     double sweepAngle,
//     Color startColor,
//     Color endColor,
//     double strokeWidth,
//   ) {
//     final rect = Rect.fromCircle(center: center, radius: radius);
//     final paint = Paint()
//       ..style = PaintingStyle.stroke
//       ..strokeWidth = strokeWidth
//       ..shader = SweepGradient(
//         startAngle: startAngle,
//         endAngle: startAngle + sweepAngle,
//         colors: [startColor, endColor],
//       ).createShader(rect);

//     canvas.drawArc(rect, startAngle, sweepAngle, false, paint);
//   }

//   @override
//   bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
// }

class GlassBorderPainter extends CustomPainter {
  final double radius;

  static const double _innerR = 10.0;
  static const double _outerR = 15.0;

  const GlassBorderPainter({required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    canvas.saveLayer(rect, Paint());

    // 1. Full uniform border — white 50%
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white.withOpacity(0.7),
    );

    // 2. Radial erase at top-right and bottom-left corners
    void eraseCorner(Offset corner) {
      final shaderRect = Rect.fromCircle(center: corner, radius: _outerR);
      canvas.drawCircle(
        corner,
        _outerR,
        Paint()
          ..blendMode = BlendMode.dstOut
          ..shader = RadialGradient(
            colors: [Colors.black, Colors.black, Colors.transparent],
            stops: [0.0, _innerR / _outerR, 1.0],
          ).createShader(shaderRect),
      );
    }

    eraseCorner(Offset(size.width, 0)); // top-right  → transparent
    eraseCorner(Offset(0, size.height)); // bottom-left → transparent

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant GlassBorderPainter old) => old.radius != radius;
}

/// ===============================
/// GLASS INPUT
/// ===============================
class GlassInput extends StatelessWidget {
  const GlassInput({
    super.key,
    required this.hint,
    this.controller,
    this.padding,
    this.fontSize,
    this.contentPadding,
    this.radius,
    this.keyboardType,
    this.inputFormatters,
    this.obscureText = false,
    this.onChanged,
  });

  final String hint;
  final TextEditingController? controller;

  /// Padding around the glass container. When null, uses default (16).
  final EdgeInsets? padding;

  /// Font size for the input text. When null, uses [Theme] labelLarge.
  final double? fontSize;

  /// Content padding inside the TextField. When null, uses symmetric vertical 14.
  final EdgeInsets? contentPadding;

  /// Corner radius of the glass container. When null, uses 20.
  final double? radius;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final bool obscureText;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final effectivePadding = padding ?? const EdgeInsets.all(4);
    final effectiveContentPadding =
        contentPadding ?? const EdgeInsets.symmetric(vertical: 4);
    final effectiveFontSize =
        fontSize ?? Theme.of(context).textTheme.labelLarge?.fontSize;
    final effectiveRadius = radius ?? 20;

    return GlassSurface(
      padding: effectivePadding,
      radius: effectiveRadius,
      child: Theme(
        data: Theme.of(context).copyWith(
          inputDecorationTheme: const InputDecorationTheme(
            filled: false,
            fillColor: Colors.transparent,
            border: InputBorder.none,
            // Removes Flutter's implicit minimum-height padding on TextField.
            isDense: true,
          ),
        ),
        child: TextField(
          controller: controller,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          obscureText: obscureText,
          onChanged: onChanged,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: effectiveFontSize,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(
              color: AppColors.textPrimary.withValues(alpha: 0.5),
              fontSize: effectiveFontSize,
            ),
            border: InputBorder.none,
            // isDense: true lets contentPadding fully control the height.
            isDense: true,
            contentPadding: effectiveContentPadding,
          ),
        ),
      ),
    );
  }
}

/// ===============================
/// GLASS BUTTON
/// ===============================
class GlassButton extends StatelessWidget {
  final String text;
  final VoidCallback onTap;
  final double radius;
  final EdgeInsets padding;

  const GlassButton({
    super.key,
    required this.text,
    required this.onTap,
    this.radius = 10,
    this.padding = const EdgeInsets.symmetric(horizontal: 73, vertical: 10),
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: GlassSurface(
        padding: padding,
        radius: radius,
        child: Center(
          child: Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

/// ===============================
/// GLASS CHIP
/// ===============================
class GlassChip extends StatelessWidget {
  final String label;

  const GlassChip({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      radius: 16,
      child: Text(label, style: const TextStyle(color: Colors.white)),
    );
  }
}

/// ===============================
/// GLASS TAG CHIP — small glass pill for tags (Treats, Goals on product cards).
/// Whitish blurred background; optional [textStyle], defaults to primary (pink/red) text.
/// ===============================
class GlassTagChip extends StatelessWidget {
  const GlassTagChip({super.key, required this.label, this.textStyle});

  final String label;
  final TextStyle? textStyle;

  static const _padding = EdgeInsets.symmetric(horizontal: 10, vertical: 5);
  static const _radius = 8.0;

  @override
  Widget build(BuildContext context) {
    final style =
        textStyle ??
        TextStyle(
          color: AppColors.primary,
          fontSize: 12,
          fontWeight: FontWeight.w900,
        );
    return ClipRRect(
      borderRadius: BorderRadius.circular(_radius),
      child: Stack(
        children: [
          // ── TESTING: simple fill, no BackdropFilter ──────────────────────
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0.55),
                    Colors.white.withValues(alpha: 0.40),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(_radius),
              ),
            ),
          ),
          // ── ORIGINAL (BackdropFilter blur) — uncomment to restore ────────
          // Positioned.fill(
          //   child: BackdropFilter(
          //     filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          //     child: Container(
          //       decoration: BoxDecoration(
          //         gradient: LinearGradient(
          //           colors: [
          //             Colors.white.withValues(alpha: 0.55),
          //             Colors.white.withValues(alpha: 0.40),
          //           ],
          //           begin: Alignment.topLeft,
          //           end: Alignment.bottomRight,
          //         ),
          //         borderRadius: BorderRadius.circular(_radius),
          //       ),
          //     ),
          //   ),
          // ),
          Positioned.fill(
            child: CustomPaint(painter: GlassBorderPainter(radius: _radius)),
          ),
          Padding(
            padding: _padding,
            child: Text(label, style: style),
          ),
        ],
      ),
    );
  }
}

/// ===============================
/// GLASS ICON — glass container for an icon/image with controllable size & style.
/// Use this (not chip) when you need to wrap icons and control padding/radius/size.
/// ===============================
class GlassIcon extends StatelessWidget {
  const GlassIcon({
    super.key,
    required this.child,
    this.size = 22,
    this.padding,
    this.radius,
  });

  final Widget child;

  /// Overall size (width & height) of the icon container. Ignored if [padding] is set and child has intrinsic size.
  final double size;

  /// Padding inside the glass. Defaults to 6 if null.
  final EdgeInsets? padding;

  /// Corner radius. Defaults to 12 if null.
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final p = padding ?? const EdgeInsets.all(6);
    final r = radius ?? 12;
    return GlassSurface(
      padding: p,
      radius: r,
      child: SizedBox(width: size, height: size, child: child),
    );
  }
}

/// ===============================
/// SELECTABLE GLASS CHIP
/// Unselected: frosted glass (_GlassSurface). Selected: solid gradient fill.
/// Use [minHeight], [chipPadding], and [chipRadius] to customise size.
/// ===============================
class SelectableGlassChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Minimum height of the chip. Defaults to 70 (skin-goals size).
  final double minHeight;

  /// Padding inside the chip. Defaults to symmetric(horizontal:14, vertical:10).
  final EdgeInsets chipPadding;

  /// Corner radius. Defaults to 16.
  final double chipRadius;

  /// Font size for the label. When null, uses [Theme] bodyMedium size.
  final double? fontSize;

  /// Override label wrapping/overflow. When null, uses defaults:
  /// - selected: single-line with ellipsis
  /// - unselected: wraps naturally
  final int? labelMaxLines;
  final bool? labelSoftWrap;
  final TextOverflow? labelOverflow;

  /// When true, scales text down to fit in the available width (no letter-wrap).
  final bool fitLabel;

  const SelectableGlassChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.minHeight = 70,
    this.chipPadding = const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    this.chipRadius = 16,
    this.fontSize,
    this.labelMaxLines,
    this.labelSoftWrap,
    this.labelOverflow,
    this.fitLabel = false,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveFontSize =
        fontSize ?? Theme.of(context).textTheme.bodySmall?.fontSize;
    final effectiveMaxLines = labelMaxLines;
    final effectiveSoftWrap = labelSoftWrap ?? true;
    final effectiveOverflow = labelOverflow ?? TextOverflow.visible;

    final textWidget = Text(
      label,
      textAlign: TextAlign.center,
      softWrap: fitLabel ? false : effectiveSoftWrap,
      maxLines: effectiveMaxLines,
      overflow: effectiveOverflow,
      style: TextStyle(
        color: selected ? AppColors.textSecondary : AppColors.textPrimary,
        fontSize: effectiveFontSize,
        fontWeight: FontWeight.w700,
      ),
    );
    final labelWidget = fitLabel
        ? FittedBox(fit: BoxFit.scaleDown, child: textWidget)
        : textWidget;

    final contentHeight = minHeight - chipPadding.top - chipPadding.bottom;

    return GestureDetector(
      onTap: onTap,
      child: selected
          ? ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHeight),
              child: Container(
                padding: chipPadding,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: AppGradients.button,
                  borderRadius: BorderRadius.circular(chipRadius),
                ),
                child: Center(child: labelWidget),
              ),
            )
          : ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHeight),
              child: GlassSurface(
                padding: chipPadding,
                radius: chipRadius,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: contentHeight),
                  child: Center(child: labelWidget),
                ),
              ),
            ),
    );
  }
}

/// ===============================
/// SELECTABLE GLASS CHIP WITH ICON
/// Same as [SelectableGlassChip] but with a leading icon or image.
/// Provide [iconPath] for an image asset, or [icon] for IconData.
/// ===============================
class SelectableGlassChipWithIcon extends StatelessWidget {
  const SelectableGlassChipWithIcon({
    super.key,
    required this.label,
    this.icon,
    this.iconPath,
    this.iconSize = 20,
    this.alignment = Alignment.center,
    required this.selected,
    this.radius = 10,
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
    required this.onTap,
  }) : assert(icon != null || iconPath != null, 'Provide icon or iconPath');

  final String label;
  final IconData? icon;
  final String? iconPath;
  final double iconSize;
  final EdgeInsets? padding;
  final double radius;

  /// Alignment of the chip content (icon + label). Defaults to [Alignment.center].
  final AlignmentGeometry alignment;
  final bool selected;
  final VoidCallback onTap;

  Widget _buildLeading(BuildContext context) {
    if (iconPath != null && iconPath!.isNotEmpty) {
      return SizedBox(
        width: iconSize,
        height: iconSize,
        child: Image.asset(
          iconPath!,
          fit: BoxFit.contain,
          color: AppColors.textPrimary,
          cacheWidth: iconSize.toInt(),
          cacheHeight: iconSize.toInt(),
          errorBuilder: (_, __, ___) => Icon(
            icon ?? Icons.image_not_supported,
            size: iconSize,
            color: AppColors.textPrimary,
          ),
        ),
      );
    }
    return Icon(icon!, size: iconSize, color: AppColors.textPrimary);
  }

  @override
  Widget build(BuildContext context) {
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildLeading(context),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ],
    );
    final effectivePadding =
        padding ?? const EdgeInsets.symmetric(horizontal: 5, vertical: 5);
    return GestureDetector(
      onTap: onTap,
      child: selected
          ? Container(
              alignment: alignment,
              padding: effectivePadding,
              decoration: BoxDecoration(
                gradient: AppGradients.button,
                borderRadius: BorderRadius.circular(radius),
              ),
              child: content,
            )
          : GlassSurface(
              padding: effectivePadding,
              radius: 10,
              child: Align(alignment: alignment, child: content),
            ),
    );
  }
}

/// ===============================
/// GLASS ACTION BUTTON
/// A tappable [GlassSection] with a leading image asset and a text label.
/// Use [iconPath] for an image asset; falls back to [fallbackIcon] on error.
/// ===============================
class GlassActionButton extends StatelessWidget {
  const GlassActionButton({
    super.key,
    required this.label,
    required this.iconPath,
    required this.onPressed,
    this.fontSize,
    this.fallbackIcon = Icons.touch_app,
  });

  final String label;
  final String iconPath;
  final VoidCallback onPressed;

  /// Font size for the label. When null, uses [Theme] bodyLarge size.
  final double? fontSize;

  /// Icon shown when [iconPath] fails to load.
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: GlassSection(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: Image.asset(
                iconPath,
                fit: BoxFit.contain,
                cacheWidth: 24,
                cacheHeight: 24,
                errorBuilder: (_, __, ___) =>
                    Icon(fallbackIcon, size: 24, color: AppColors.textPrimary),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                label,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: fontSize,
                ),
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ===============================
/// GLASS SECTION
/// ===============================
class GlassSection extends StatelessWidget {
  final Widget child;
  final double sigma;

  const GlassSection({super.key, required this.child, this.sigma = 20});

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      padding: const EdgeInsets.all(20),
      radius: 24,
      sigma: sigma,
      child: child,
    );
  }
}

/// ===============================
/// EXAMPLE SCREEN
/// ===============================
class GlassExampleScreen extends StatelessWidget {
  const GlassExampleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.blueGrey.shade900,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              GlassInput(hint: "Email"),
              const SizedBox(height: 20),

              GlassInput(hint: "Password"),
              const SizedBox(height: 20),

              GlassButton(text: "Login", onTap: () {}),
              const SizedBox(height: 20),

              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  GlassChip(label: "Flutter"),
                  SizedBox(width: 12),
                  GlassChip(label: "iOS Style"),
                ],
              ),
              const SizedBox(height: 30),

              GlassSection(
                child: Column(
                  children: const [
                    Text(
                      "Glass Section",
                      style: TextStyle(color: Colors.white, fontSize: 18),
                    ),
                    SizedBox(height: 10),
                    Text(
                      "Reusable glass container with alternate corner fade.",
                      style: TextStyle(color: Colors.white70),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

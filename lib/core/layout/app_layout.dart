import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// Centralized responsive layout rules.
///
/// Important: We intentionally *derive* everything from the current [BuildContext]
/// (MediaQuery) so the UI updates correctly on rotate / resize (web/desktop).
class AppLayout {
  static const double portraitMaxWidth = 700.0;
  static const double landscapeMaxWidth = 890.0;

  /// Phone breakpoint — same value used by [AppTheme].
  static const double _phoneBreakpoint = 600.0;

  static Orientation orientation(BuildContext context) =>
      MediaQuery.orientationOf(context);

  static bool isLandscape(BuildContext context) =>
      orientation(context) == Orientation.landscape;

  /// True when the device is a phone (width < 600 dp).
  static bool isMobile(BuildContext context) =>
      MediaQuery.sizeOf(context).width < _phoneBreakpoint;

  /// Consistent content width across the app:
  /// - portrait: 700
  /// - landscape: 850
  static double contentMaxWidth(BuildContext context) =>
      isLandscape(context) ? landscapeMaxWidth : portraitMaxWidth;

  /// Responsive insets that keep portrait UI identical (w/h),
  /// but avoid landscape distortion by using `.r` (min scale).
  static EdgeInsets insets(
    BuildContext context, {
    num horizontal = 0,
    num vertical = 0,
  }) {
    if (isLandscape(context)) {
      return EdgeInsets.symmetric(
        horizontal: horizontal.r,
        vertical: vertical.r,
      );
    }
    return EdgeInsets.symmetric(horizontal: horizontal.w, vertical: vertical.h);
  }

  /// Default page padding used by most pages.
  /// On phones the horizontal inset is tighter (16 instead of 24).
  static EdgeInsets pagePadding(
    BuildContext context, {
    num? horizontal,
    num vertical = 16,
  }) {
    final h = horizontal ?? (isMobile(context) ? 16 : 24);
    return insets(context, horizontal: h, vertical: vertical);
  }
}

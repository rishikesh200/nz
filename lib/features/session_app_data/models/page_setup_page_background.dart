import 'package:flutter/material.dart';

import 'package:nyufaz/core/theme/app_gradients.dart';

/// Builds the same conic sweep as [AppGradients.angular], using admin colors when set.
///
/// Always returns a [SweepGradient]: `[primary, secondary, primary]` with
/// [AppGradients.brandConicPrimary] / [AppGradients.brandConicSecondary] as fallbacks
/// (identical to the previous hardcoded angular background).
abstract class PageSetupPageBackground {
  /// Resolved page-setup background colors (same source as the shell conic sweep).
  static ({Color primary, Color secondary}) resolvedBackgroundColors(
    Map<String, dynamic> externalFields,
  ) {
    final bg = externalFields['background'];
    Map<String, dynamic>? bgMap;
    if (bg is Map) {
      bgMap = Map<String, dynamic>.from(bg);
    }

    final primaryStr = _string(bgMap?['primary_color']) ??
        _string(externalFields['primary_color']);
    final secondaryStr = _string(bgMap?['secondary_color']) ??
        _string(externalFields['secondary_color']);

    final cPrimary = parseCssColor(primaryStr);
    final cSecondary = parseCssColor(secondaryStr);

    final primary = cPrimary ?? AppGradients.brandConicPrimary;
    final secondary = cSecondary ?? AppGradients.brandConicSecondary;

    return (primary: primary, secondary: secondary);
  }

  /// Reads `external_fields.background` and legacy `primary_color` / `secondary_color`.
  /// Ignores `type` / `gradient_angle` — the app always uses the brand conic layout.
  static SweepGradient sweepFromExternalFields(
    Map<String, dynamic> externalFields,
  ) {
    final c = resolvedBackgroundColors(externalFields);
    return AppGradients.brandConicSweep(c.primary, c.secondary);
  }

  static String? _string(dynamic v) {
    if (v is String) {
      final t = v.trim();
      return t.isEmpty ? null : t;
    }
    return null;
  }

  /// Hex `#RGB`, `#RRGGBB`, `#AARRGGBB`.
  static Color? parseCssColor(String? input) {
    if (input == null) return null;
    var s = input.trim();
    if (s.isEmpty) return null;
    if (s.startsWith('#')) s = s.substring(1);
    if (s.length == 3) {
      final r = s[0], g = s[1], b = s[2];
      s = '$r$r$g$g$b$b';
    }
    if (s.length == 6) {
      final v = int.tryParse(s, radix: 16);
      if (v == null) return null;
      return Color(0xFF000000 | v);
    }
    if (s.length == 8) {
      final v = int.tryParse(s, radix: 16);
      if (v == null) return null;
      return Color(v);
    }
    return null;
  }
}

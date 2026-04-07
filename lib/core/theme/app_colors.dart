import 'package:flutter/material.dart';

/// All color constants for NYUFAZ. No hardcoded colors in feature files.
/// Logo/button gradients live in app_gradients.dart; shadows in app_shadows.dart.
abstract class AppColors {
  static const Color primary = Color(0xFFFF3F7F);
  static const Color background = Color(0xFFF8FAFC);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color accent = Color(0xFF389492);
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFFFFFFFF);
  static const Color cardBackground = Color(0xFFFFFFFF);
  static const Color borderColor = Color(0xFFE2E8F0);

  /// Splash background (vertical) uses same stops as logo gradient — see AppGradients.
  static const Color gradientPink = Color(0xFFFF3F7F);
  static const Color gradientMauve = Color(0xFFC45884);
  static const Color gradientPurple = Color(0xFF84738B);
  static const Color gradientTealMid = Color(0xFF558790);
  static const Color gradientTeal = Color(0xFF389492);
  static const Color gradientTealDark = Color(0xFF2E9994);

  /// Skin analysis indicator fills (circular progress)
  static const Color accentGreen = Color(0xFF22C55E);
  static const Color accentYellow = Color(0xFFEAB308);
  static const Color accentRed = Color(0xFFEF4444);
  static const Color accentOrange = Color(0xFFF97316);
  static const Color accentTeal = Color(0xFF14B8A6);
}

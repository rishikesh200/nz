import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:nyufaz/core/theme/app_colors.dart';

abstract class AppTheme {
  /// Breakpoint: screens narrower than this are treated as phones.
  static const double _phoneBreakpoint = 600.0;

  static bool isPhone(BuildContext context) =>
      MediaQuery.sizeOf(context).width < _phoneBreakpoint;

  /// Returns the app [ThemeData] with font sizes tuned for the current device:
  /// - tablet (≥ 600 dp) → original sizes, unchanged
  /// - phone  (< 600 dp) → proportionally smaller sizes
  static ThemeData theme(BuildContext context) =>
      _build(phone: isPhone(context));

  /// Tablet-only static getter kept for contexts that have no BuildContext.
  static ThemeData get light => _build(phone: false);

  static ThemeData _build({required bool phone}) {
    // ── Font sizes ─────────────────────────────────────────────────────────
    // Tablet values are the original, unchanged sizes.
    // Phone values are scaled to be readable on small screens.
    final double displayLargeSz    = phone ? 22 : 32;
    final double displayMediumSz   = phone ? 20 : 28;
    final double headlineMediumSz  = phone ? 22 : 34;
    final double titleLargeSz      = phone ? 22 : 35;
    final double titleMediumSz     = phone ? 17 : 25;
    final double titleSmallSz      = phone ? 14 : 20;
    final double bodyLargeSz       = phone ? 14 : 18;
    final double bodyMediumSz      = phone ? 12 : 15;
    final double bodySmallSz       = phone ? 11 : 13;
    final double labelLargeSz      = phone ? 15 : 22;
    final double labelMediumSz     = phone ? 12 : 14;
    final double labelSmallSz      = phone ? 11 : 13;

    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.light(
        primary: AppColors.primary,
        surface: AppColors.surface,
        onPrimary: Colors.white,
        onSurface: AppColors.textPrimary,
        onSurfaceVariant: AppColors.textSecondary,
        outline: AppColors.borderColor,
      ),
      scaffoldBackgroundColor: AppColors.background,
      cardTheme: CardThemeData(
        color: AppColors.cardBackground,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.borderColor, width: 1),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          side: const BorderSide(color: AppColors.borderColor),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),
      textTheme: GoogleFonts.interTextTheme().copyWith(
        displayLarge: GoogleFonts.inter(
          fontSize: displayLargeSz,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
        displayMedium: GoogleFonts.inter(
          fontSize: displayMediumSz,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        headlineMedium: GoogleFonts.inter(
          fontSize: headlineMediumSz,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        titleLarge: GoogleFonts.inter(
          fontSize: titleLargeSz,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        titleMedium: GoogleFonts.inter(
          fontSize: titleMediumSz,
          fontWeight: FontWeight.w500,
          color: AppColors.textPrimary,
        ),
        titleSmall: GoogleFonts.inter(
          fontSize: titleSmallSz,
          fontWeight: FontWeight.w500,
          color: AppColors.textPrimary,
        ),
        bodyLarge: GoogleFonts.inter(
          fontSize: bodyLargeSz,
          fontWeight: FontWeight.w400,
          color: AppColors.textPrimary,
        ),
        bodyMedium: GoogleFonts.inter(
          fontSize: bodyMediumSz,
          fontWeight: FontWeight.w400,
          color: AppColors.textSecondary,
        ),
        bodySmall: GoogleFonts.inter(
          fontSize: bodySmallSz,
          fontWeight: FontWeight.w400,
          color: AppColors.textPrimary,
        ),
        labelLarge: GoogleFonts.inter(
          fontSize: labelLargeSz,
          fontWeight: FontWeight.w500,
          color: AppColors.textPrimary,
        ),
        labelMedium: GoogleFonts.inter(
          fontSize: labelMediumSz,
          fontWeight: FontWeight.w500,
          color: AppColors.textPrimary,
        ),
        labelSmall: GoogleFonts.inter(
          fontSize: labelSmallSz,
          fontWeight: FontWeight.w500,
          color: AppColors.textPrimary,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        centerTitle: true,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surface,
        selectedColor: AppColors.primary.withValues(alpha: 0.2),
        labelStyle:
            GoogleFonts.inter(fontSize: labelMediumSz, color: AppColors.textPrimary),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }
}

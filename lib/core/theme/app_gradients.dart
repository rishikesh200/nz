import 'package:flutter/material.dart';
import 'dart:math' show pi;

/// Gradients used across all pages (logo, angular/conic, buttons).
abstract class AppGradients {
  /// Logo / NYUFAZ text: linear 90deg
  static const LinearGradient logo = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [
      Color(0xFFFF3F7F),
      Color(0xFFC45884),
      Color(0xFF84738B),
      Color(0xFF558790),
      Color(0xFF389492),
      Color(0xFF2E9994),
    ],
    stops: [0.0, 0.22, 0.486, 0.711, 0.883, 0.981],
  );

  /// Default conic “primary” / “secondary” (same as [angular] stops).
  static const Color brandConicPrimary = Color(0xFF55CDDD);
  static const Color brandConicSecondary = Color(0xFFFF80AA);

  /// Conic sweep: primary → secondary → primary (matches [angular] geometry).
  static SweepGradient brandConicSweep(Color primary, Color secondary) {
    return SweepGradient(
      center: Alignment.center,
      startAngle: pi / 2,
      endAngle: pi / 2 + 2 * pi,
      colors: [primary, secondary, primary],
      stops: const [0.0, 183.46 / 360.0, 1.0],
    );
  }

  /// Background: conic-gradient(from 180deg at 50% 50%, #55CDDD 0deg, #FF80AA 183.46deg, #55CDDD 360deg)
  /// CSS 180deg = bottom; Flutter SweepGradient 0 = right, so bottom = pi/2.
  static final SweepGradient angular = brandConicSweep(
    brandConicPrimary,
    brandConicSecondary,
  );

  /// Start screen: smooth vertical blend (same palette as conic — no hard line).
  /// Pink/lavender top → teal bottom.
  static const LinearGradient splashSmooth = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0xFFFF80AA),  // pink top
      Color(0xFFB88BA8),  // soft lavender mid
      Color(0xFF55CDDD),  // teal bottom
    ],
    stops: [0.0, 0.5, 1.0],
  );

  /// CTA / primary buttons: linear 180deg, #923A57 0%, #FF3F7F 100%
  static const LinearGradient button = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0xFF923A57),
      Color(0xFFFF3F7F),
    ],
  );
}

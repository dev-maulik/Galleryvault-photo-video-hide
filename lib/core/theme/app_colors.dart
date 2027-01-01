import 'package:flutter/material.dart';

/// Brand and semantic color tokens for HiddenBox.
/// Dark-first palette with purple, indigo, and blue accents.
abstract final class AppColors {
  // Brand Accents
  static const Color primaryPurple = Color(0xFF7C4DFF);
  static const Color primaryIndigo = Color(0xFF536DFE);
  static const Color accentBlue = Color(0xFF448AFF);
  static const Color accentCyan = Color(0xFF00B8D4);

  // Dark Theme Surfaces
  static const Color darkBackground = Color(0xFF0B0D14);
  static const Color darkSurface = Color(0xFF131622);
  static const Color darkSurfaceElevated = Color(0xFF1B1F30);
  static const Color darkSurfaceVariant = Color(0xFF242A40);
  static const Color darkBorder = Color(0xFF2D334D);
  static const Color darkTextPrimary = Color(0xFFF3F5FA);
  static const Color darkTextSecondary = Color(0xFFA0A8C2);

  // Light Theme Surfaces
  static const Color lightBackground = Color(0xFFF6F7FB);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceElevated = Color(0xFFF0F2F9);
  static const Color lightSurfaceVariant = Color(0xFFE5E9F5);
  static const Color lightBorder = Color(0xFFD5DCEB);
  static const Color lightTextPrimary = Color(0xFF111420);
  static const Color lightTextSecondary = Color(0xFF59627A);

  // Semantic Colors
  static const Color success = Color(0xFF22C55E);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);
  static const Color info = Color(0xFF3B82F6);

  // Brand Gradient
  static const LinearGradient brandGradient = LinearGradient(
    colors: [primaryPurple, primaryIndigo, accentBlue],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

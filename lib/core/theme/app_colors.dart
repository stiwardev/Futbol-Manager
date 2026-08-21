import 'package:flutter/material.dart';

class AppColors {
  // ── Primary brand ──────────────────────────────────────────────
  static const Color primary = Color(0xFF00BFA5); // Neon Teal
  static const Color primaryDark = Color(0xFF0F766E); // Teal darker
  static const Color secondary = Color(0xFF00E5FF); // Electric Blue
  static const Color accent = Color(0xFFFFC107); // Gold

  // ── DARK MODE backgrounds ──────────────────────────────────────
  // Palette matches the squad screen (Tailwind gray-900 / 800 / 700)
  static const Color backgroundDark = Color(0xFF111827); // gray-900
  static const Color cardDark = Color(0xFF1F2937); // gray-800
  static const Color cardDark2 = Color(0xFF374151); // gray-700

  // ── LIGHT MODE backgrounds ─────────────────────────────────────
  static const Color backgroundLight = Color(0xFFF3F4F6);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color cardLight2 = Color(0xFFE5E7EB);

  // ── Text DARK ──────────────────────────────────────────────────
  static const Color textPrimary = Color(0xFFF9FAFB); // white-ish
  static const Color textSecondary = Color(0xFF9CA3AF); // gray-400
  static const Color textMuted = Color(0xFF6B7280); // gray-500

  // ── Text LIGHT ─────────────────────────────────────────────────
  static const Color textPrimaryLight = Color(0xFF1F2937);
  static const Color textSecondaryLight = Color(0xFF6B7280);
  static const Color textMutedLight = Color(0xFF9CA3AF);

  // ── Status ─────────────────────────────────────────────────────
  static const Color red = Color(0xFFFC4444);
  static const Color blue = Color(0xFF4299E1);
  static const Color green = Color(0xFF48BB78);
  static const Color purple = Color(0xFF9F7AEA);

  // ── Dividers ───────────────────────────────────────────────────
  static const Color divider = Color(0xFF374151); // gray-700
  static const Color dividerLight = Color(0xFFE5E7EB);

  // ── Helpers ────────────────────────────────────────────────────
  /// Returns the appropriate color based on current theme brightness.
  static Color surface(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? cardDark
        : cardLight;
  }

  static Color surface2(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? cardDark2
        : cardLight2;
  }

  static Color background(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? backgroundDark
        : backgroundLight;
  }

  static Color textP(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? textPrimary
        : textPrimaryLight;
  }

  static Color textS(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? textSecondary
        : textSecondaryLight;
  }

  static Color textM(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? textMuted
        : textMutedLight;
  }

  static Color div(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? divider
        : dividerLight;
  }
}

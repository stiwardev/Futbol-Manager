import 'package:flutter/material.dart';

/// Design Tokens - Single source of truth for spacing, radius, elevation,
/// motion and other visual primitives in Futbol Manager.
///
/// Use these instead of hardcoded magic numbers. They are theme-agnostic
/// (not dark/light specific) and were derived from the existing FmCard,
/// FmBottomNavBar and FmTopBar components to keep visual consistency.
class DesignTokens {
  DesignTokens._();

  // ── Spacing scale (multiples of 4) ──────────────────────────────
  /// 4 px
  static const double space1 = 4;
  /// 8 px
  static const double space2 = 8;
  /// 12 px
  static const double space3 = 12;
  /// 16 px (default screen padding)
  static const double space4 = 16;
  /// 24 px
  static const double space5 = 24;
  /// 32 px
  static const double space6 = 32;
  /// 48 px
  static const double space8 = 48;
  /// 64 px
  static const double space10 = 64;

  // ── Border radius ───────────────────────────────────────────────
  /// Small radius (chips, pills)
  static const double radiusSm = 6;
  /// Default card radius (mobile)
  static const double radiusMd = 12;
  /// Standard card radius (desktop, tablet)
  static const double radiusLg = 16;
  /// Extra large (modals, bottom sheets)
  static const double radiusXl = 24;
  /// Pill shape
  static const double radiusFull = 999;

  // ── Elevation / shadows ────────────────────────────────────────
  /// Subtle (default cards)
  static const double elevation1 = 2;
  /// Medium (raised elements, dialogs)
  static const double elevation2 = 6;
  /// High (modals, popovers)
  static const double elevation3 = 16;
  /// Maximum (snackbars, app headers)
  static const double elevation4 = 24;

  // ── Icon sizes ─────────────────────────────────────────────────
  /// 16 px (inline)
  static const double iconSm = 16;
  /// 20 px (default)
  static const double iconMd = 20;
  /// 24 px (toolbar)
  static const double iconLg = 24;
  /// 32 px (feature)
  static const double iconXl = 32;
  /// 48 px (hero, empty state)
  static const double iconHero = 48;

  // ── Touch targets ──────────────────────────────────────────────
  /// Minimum recommended touch target (Material guideline).
  static const double touchMin = 48;
  /// Comfortable touch target (used in FmBottomNavBar, FmTopBar).
  static const double touchMd = 56;

  // ── Motion / animation ─────────────────────────────────────────
  static const Duration motionFast = Duration(milliseconds: 150);
  static const Duration motionBase = Duration(milliseconds: 250);
  static const Duration motionSlow = Duration(milliseconds: 400);
  static const Duration motionScreen = Duration(milliseconds: 500);

  /// Standard easing curve for most animations.
  static const Curve motionCurve = Curves.easeInOutCubic;
  static const Curve motionEnter = Curves.easeOutCubic;
  static const Curve motionExit = Curves.easeInCubic;

  // ── Component dimensions ───────────────────────────────────────
  /// Standard height for a primary button.
  static const double buttonHeight = 52;
  /// Standard height for a secondary / chip button.
  static const double buttonHeightSm = 36;
  /// Bottom navigation bar height (above safe area).
  static const double bottomNavHeight = 64;
  /// Top app bar height (above safe area).
  static const double topBarHeight = 56;

  // ── Divider / borders ──────────────────────────────────────────
  static const double borderHairline = 0.5;
  static const double borderThin = 1;
  static const double borderThick = 2;

  // ── Semantic status colors ─────────────────────────────────────
  /// Success (wins, completed transfers, healthy finances).
  static const Color success = Color(0xFF22C55E);
  /// Warning (low funds, minor injury, low morale).
  static const Color warning = Color(0xFFF59E0B);
  /// Danger (losses, major injury, critical finances, red cards).
  static const Color danger = Color(0xFFEF4444);
  /// Info (neutral notifications, neutral events).
  static const Color info = Color(0xFF3B82F6);
  /// Neutral (secondary actions, disabled state).
  static const Color neutral = Color(0xFF9CA3AF);

  // ── Match status colors ────────────────────────────────────────
  /// Win.
  static const Color matchWin = Color(0xFF22C55E);
  /// Draw.
  static const Color matchDraw = Color(0xFFF59E0B);
  /// Loss.
  static const Color matchLoss = Color(0xFFEF4444);
  /// Scheduled / not played yet.
  static const Color matchScheduled = Color(0xFF6B7280);
  /// Live.
  static const Color matchLive = Color(0xFFEF4444);
}


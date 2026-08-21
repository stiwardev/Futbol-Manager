import 'package:flutter/material.dart';

/// Responsive utility for Football Manager.
///
/// Usage:
///   final r = Responsive.of(context);
///   r.sp(16)   → scaled font size
///   r.w(100)   → scaled width fraction
///   r.hp(0.1)  → 10% of screen height
///   r.isPhone  → true on small screens
///   r.isTablet → true on medium screens
///   r.isDesktop → true on large screens (web/desktop)
class Responsive {
  final double screenWidth;
  final double screenHeight;
  final double pixelRatio;
  final double textScale;

  const Responsive._({
    required this.screenWidth,
    required this.screenHeight,
    required this.pixelRatio,
    required this.textScale,
  });

  factory Responsive.of(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Responsive._(
      screenWidth: mq.size.width,
      screenHeight: mq.size.height,
      pixelRatio: mq.devicePixelRatio,
      textScale: mq.textScaler.scale(1.0),
    );
  }

  // ── Breakpoints ─────────────────────────────────────────────────
  bool get isPhone => screenWidth < 600;
  bool get isTablet => screenWidth >= 600 && screenWidth < 1024;
  bool get isDesktop => screenWidth >= 1024;
  bool get isSmallPhone => screenWidth < 360;

  // ── Scaled font size (respects system text scale but caps it) ───
  /// Returns a font size scaled to the current screen, capped to avoid
  /// oversized text on large displays.
  double sp(double size) {
    final scaled = size * (screenWidth / 390); // 390 = base iPhone 14 width
    // Clamp: smaller screens shrink, larger screens grow but cap at 1.4×
    return scaled.clamp(size * 0.8, size * 1.4);
  }

  // ── Percentage of screen width ───────────────────────────────────
  double wp(double percent) => screenWidth * percent / 100;

  // ── Percentage of screen height ──────────────────────────────────
  double hp(double percent) => screenHeight * percent / 100;

  // ── Adaptive spacing ────────────────────────────────────────────
  /// Scales a spacing/size value linearly with the screen width.
  double s(double size) {
    final factor = (screenWidth / 390).clamp(0.75, 1.5);
    return size * factor;
  }

  // ── Adaptive icon size ──────────────────────────────────────────
  double icon(double size) => s(size).clamp(size * 0.85, size * 1.3);

  // ── Column count for grids ──────────────────────────────────────
  int get gridColumns {
    if (isDesktop) return 4;
    if (isTablet) return 3;
    return 2;
  }

  // ── Horizontal padding for screen content ───────────────────────
  double get screenPadding {
    if (isDesktop) return wp(10);
    if (isTablet) return 24;
    return 16;
  }

  // ── Max content width (for large screens) ───────────────────────
  double get maxContentWidth {
    if (isDesktop) return 900;
    if (isTablet) return double.infinity;
    return double.infinity;
  }

  // ── Card border radius ──────────────────────────────────────────
  double get cardRadius {
    if (isTablet || isDesktop) return 20;
    return 14;
  }
}

/// Extension to access Responsive without storing it in a variable.
extension ResponsiveContext on BuildContext {
  Responsive get r => Responsive.of(this);
}

/// Widget that constrains its child to [Responsive.maxContentWidth] and
/// centers it — useful for web/desktop layouts.
class ResponsiveConstraint extends StatelessWidget {
  const ResponsiveConstraint({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final r = Responsive.of(context);
    if (!r.isDesktop) return child;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: r.maxContentWidth),
        child: child,
      ),
    );
  }
}

/// A responsive [SizedBox] that scales the height with the screen.
class RGap extends StatelessWidget {
  const RGap(this.size, {super.key});
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(height: Responsive.of(context).s(size));
  }
}

/// A responsive horizontal [SizedBox] that scales the width with the screen.
class RGapH extends StatelessWidget {
  const RGapH(this.size, {super.key});
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(width: Responsive.of(context).s(size));
  }
}

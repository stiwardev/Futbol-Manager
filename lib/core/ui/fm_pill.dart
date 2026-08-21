import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/design_tokens.dart';

/// FmPill - Small, theme-aware status chip used across the app for
/// things like position (GK/CB), status (Injured/Banned), value (OVR 87).
/// Fixes BUG-023.
enum FmPillVariant {
  /// Filled, brand color.
  primary,
  /// Soft success.
  success,
  /// Soft warning.
  warning,
  /// Soft danger.
  danger,
  /// Soft info.
  info,
  /// Neutral / outlined.
  neutral,
  /// Filled with dark surface.
  solid,
}

class FmPill extends StatelessWidget {
  const FmPill({
    super.key,
    required this.label,
    this.variant = FmPillVariant.primary,
    this.icon,
    this.compact = false,
  });

  /// Pill text.
  final String label;

  /// Visual variant.
  final FmPillVariant variant;

  /// Optional leading icon.
  final IconData? icon;

  /// If true, the pill is shorter and uses smaller text. Useful for
  /// dense lists like squad/transfer screens.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = _resolve(context, variant);
    final padH = compact ? DesignTokens.space2 : DesignTokens.space3;
    final padV = compact ? 2.0 : DesignTokens.space1 + 2;
    final fontSize = compact ? 10.0 : 12.0;
    final iconSize = compact ? 12.0 : 14.0;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
      decoration: BoxDecoration(
        color: colors.bg,
        borderRadius: BorderRadius.circular(DesignTokens.radiusFull),
        border: colors.border != null
            ? Border.all(color: colors.border!, width: 0.8)
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, color: colors.fg, size: iconSize),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: colors.fg,
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }

  static _PillColors _resolve(BuildContext context, FmPillVariant v) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    switch (v) {
      case FmPillVariant.primary:
        return _PillColors(
          bg: AppColors.primary.withValues(alpha: isDark ? 0.18 : 0.12),
          fg: isDark ? AppColors.primary : AppColors.primaryDark,
        );
      case FmPillVariant.success:
        return _PillColors(
          bg: DesignTokens.success.withValues(alpha: isDark ? 0.18 : 0.12),
          fg: DesignTokens.success,
        );
      case FmPillVariant.warning:
        return _PillColors(
          bg: DesignTokens.warning.withValues(alpha: isDark ? 0.18 : 0.14),
          fg: DesignTokens.warning,
        );
      case FmPillVariant.danger:
        return _PillColors(
          bg: DesignTokens.danger.withValues(alpha: isDark ? 0.18 : 0.12),
          fg: DesignTokens.danger,
        );
      case FmPillVariant.info:
        return _PillColors(
          bg: DesignTokens.info.withValues(alpha: isDark ? 0.18 : 0.12),
          fg: DesignTokens.info,
        );
      case FmPillVariant.neutral:
        return _PillColors(
          bg: AppColors.surface2(context),
          fg: AppColors.textS(context),
        );
      case FmPillVariant.solid:
        return _PillColors(
          bg: AppColors.surface2(context),
          fg: AppColors.textP(context),
          border: AppColors.div(context),
        );
    }
  }
}

class _PillColors {
  final Color bg;
  final Color fg;
  final Color? border;
  _PillColors({required this.bg, required this.fg, this.border});
}


import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/design_tokens.dart';

/// FmCard - Standard card surface for Futbol Manager.
///
/// Centralizes padding, radius, border and shadow so every screen
/// looks like part of the same product. New code should use this
/// instead of raw Container with BoxDecoration.
class FmCard extends StatelessWidget {
  const FmCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(DesignTokens.space4),
    this.borderRadius = DesignTokens.radiusLg,
    this.withShadow = true,
    this.withBorder = true,
    this.color,
    this.onTap,
  });

  final Widget child;
  final EdgeInsets padding;
  final double borderRadius;
  final bool withShadow;
  final bool withBorder;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = color ?? AppColors.surface(context);
    final border = AppColors.div(context);

    final decoration = BoxDecoration(
      color: surface,
      borderRadius: BorderRadius.circular(borderRadius),
      border: withBorder
          ? Border.all(color: border, width: DesignTokens.borderThin)
          : null,
      boxShadow: withShadow
          ? [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.06),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ]
          : null,
    );

    final body = Container(
      padding: padding,
      decoration: decoration,
      child: child,
    );

    if (onTap == null) return body;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(borderRadius),
        child: body,
      ),
    );
  }
}


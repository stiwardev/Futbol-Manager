import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/design_tokens.dart';

/// FmSectionHeader - Reusable section title used at the top of each
/// dashboard card, list or panel. Fixes BUG-022.
class FmSectionHeader extends StatelessWidget {
  const FmSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.trailing,
    this.onTrailingTap,
  });

  /// Bold section title.
  final String title;

  /// Optional supporting text (e.g. counter).
  final String? subtitle;

  /// Optional leading icon.
  final IconData? icon;

  /// Optional trailing widget (e.g. 'Ver todo' button).
  final Widget? trailing;

  /// Tap callback for the trailing action. If null, the trailing is
  /// rendered but not tappable.
  final VoidCallback? onTrailingTap;

  @override
  Widget build(BuildContext context) {
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: DesignTokens.space4,
        vertical: DesignTokens.space2,
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, color: textP, size: DesignTokens.iconMd),
            const SizedBox(width: DesignTokens.space2),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: textP,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.1,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      color: textS,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: DesignTokens.space2),
            onTrailingTap == null
                ? trailing!
                : InkWell(
                    onTap: onTrailingTap,
                    borderRadius: BorderRadius.circular(DesignTokens.radiusSm),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: DesignTokens.space2,
                        vertical: DesignTokens.space1,
                      ),
                      child: trailing!,
                    ),
                  ),
          ],
        ],
      ),
    );
  }
}


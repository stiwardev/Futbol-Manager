import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/design_tokens.dart';

/// FmEmptyState - A reusable, professional empty/zero-data state.
///
/// Replaces the lonely CircularProgressIndicator or blank space that
/// appears when a list, inbox or market has no data. Fixes BUG-020.
class FmEmptyState extends StatelessWidget {
  const FmEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  /// Big icon at the top. Use outlined, rounded Material icons.
  final IconData icon;

  /// Bold headline, e.g. 'Sin mensajes'.
  final String title;

  /// Optional secondary text, e.g. explanation or tip.
  final String? subtitle;

  /// Optional CTA label, e.g. 'Ir al mercado'.
  final String? actionLabel;

  /// Optional CTA callback. If null, the action button is hidden.
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);
    final surface = AppColors.surface2(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.space6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: surface,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: DesignTokens.iconHero,
                color: textS,
              ),
            ),
            const SizedBox(height: DesignTokens.space5),
            Text(
              title,
              style: TextStyle(
                color: textP,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                height: 1.3,
              ),
              textAlign: TextAlign.center,
            ),
            if (subtitle != null) ...[
              const SizedBox(height: DesignTokens.space2),
              Text(
                subtitle!,
                style: TextStyle(
                  color: textS,
                  fontSize: 14,
                  height: 1.4,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: DesignTokens.space5),
              ElevatedButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}


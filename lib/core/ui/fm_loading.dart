import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/design_tokens.dart';

/// FmLoading - A consistent loading indicator.
///
/// Use as a body replacement while a stream/future is loading.
/// It is theme-aware and never wider than its parent. Fixes BUG-021.
class FmLoading extends StatelessWidget {
  const FmLoading({super.key, this.message});

  /// Optional small caption below the spinner.
  final String? message;

  @override
  Widget build(BuildContext context) {
    final textS = AppColors.textS(context);

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 32,
            height: 32,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
          if (message != null) ...[
            const SizedBox(height: DesignTokens.space3),
            Text(
              message!,
              style: TextStyle(color: textS, fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

/// FmLoadingOverlay - Drop a spinner on top of any widget while [busy].
class FmLoadingOverlay extends StatelessWidget {
  const FmLoadingOverlay({super.key, required this.busy, required this.child});

  final bool busy;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        if (busy)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black.withValues(alpha: 0.4),
              child: const Center(
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
              ),
            ),
          ),
      ],
    );
  }
}


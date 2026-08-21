import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../utils/responsive.dart';

class FmTopBar extends StatelessWidget {
  const FmTopBar({super.key, required this.title, this.onBack, this.trailing});

  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final bg = AppColors.surface(context);
    final border = AppColors.div(context);
    final textP = AppColors.textP(context);
    final r = Responsive.of(context);
    final buttonSize = r.s(44);

    final leading = onBack == null
        ? SizedBox(width: buttonSize, height: buttonSize)
        : IconButton(
            icon: Icon(
              Icons.arrow_back_rounded,
              color: textP,
              size: r.icon(22),
            ),
            onPressed: onBack,
          );

    final end = trailing ?? SizedBox(width: buttonSize, height: buttonSize);

    return Container(
      decoration: BoxDecoration(
        color: bg,
        border: Border(bottom: BorderSide(color: border)),
      ),
      padding: EdgeInsets.symmetric(horizontal: r.s(4), vertical: r.s(6)),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            leading,
            Expanded(
              child: Text(
                title,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: r.sp(20),
                  fontWeight: FontWeight.w700,
                  color: textP,
                  letterSpacing: 0.8,
                  height: 1,
                ),
              ),
            ),
            end,
          ],
        ),
      ),
    );
  }
}

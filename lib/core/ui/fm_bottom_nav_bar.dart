import 'package:flutter/material.dart';

import '../../data/data_manager.dart';
import '../theme/app_colors.dart';
import '../utils/responsive.dart';

class FmBottomNavBar extends StatelessWidget {
  const FmBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTabSelected,
    required this.onCenterTap,
  });

  /// Tabs: 0=Inicio, 1=Buzón, 3=Mundo, 4=Ajustes.
  /// Index 2 is reserved for the center action button.
  final int currentIndex;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onCenterTap;

  @override
  Widget build(BuildContext context) {
    final bg = AppColors.surface(context);
    final border = AppColors.div(context);

    return Container(
      decoration: BoxDecoration(
        color: bg,
        border: Border(top: BorderSide(color: border, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            Responsive.of(context).s(12),
            Responsive.of(context).s(8),
            Responsive.of(context).s(12),
            Responsive.of(context).s(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _NavItem(
                icon: Icons.home_rounded,
                label: 'Inicio',
                isActive: currentIndex == 0,
                onTap: () => onTabSelected(0),
              ),
              StreamBuilder<int>(
                stream: DataManagerProvider.of(
                  context,
                ).messagesRepository.watchUnreadCount(),
                builder: (context, snapshot) {
                  final unread = snapshot.data ?? 0;
                  return _NavItem(
                    icon: Icons.mail_outline_rounded,
                    label: 'Buzón',
                    isActive: currentIndex == 1,
                    onTap: () => onTabSelected(1),
                    badgeCount: unread,
                  );
                },
              ),
              GestureDetector(
                onTap: onCenterTap,
                child: Transform.translate(
                  offset: Offset(0, -Responsive.of(context).s(14)),
                  child: Container(
                    width: Responsive.of(context).s(54),
                    height: Responsive.of(context).s(54),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.background(context),
                        width: 3,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.45),
                          blurRadius: 16,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.sports_soccer_rounded,
                      color: Colors.white,
                      size: Responsive.of(context).icon(24),
                    ),
                  ),
                ),
              ),
              _NavItem(
                icon: Icons.leaderboard_rounded,
                label: 'Mundo',
                isActive: currentIndex == 3,
                onTap: () => onTabSelected(3),
              ),
              _NavItem(
                icon: Icons.settings_rounded,
                label: 'Ajustes',
                isActive: currentIndex == 4,
                onTap: () => onTabSelected(4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final active = AppColors.primary;
    final inactive = AppColors.textM(context);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: Responsive.of(context).s(60),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  icon,
                  color: isActive ? active : inactive,
                  size: Responsive.of(context).icon(22),
                ),
                if (badgeCount > 0)
                  Positioned(
                    top: -4,
                    right: -6,
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      constraints: const BoxConstraints(
                        minWidth: 16,
                        minHeight: 16,
                      ),
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        badgeCount > 99 ? '99+' : '$badgeCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          height: 1.1,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
              ],
            ),
            SizedBox(height: Responsive.of(context).s(2)),
            Text(
              label,
              style: TextStyle(
                fontSize: Responsive.of(context).sp(10),
                fontWeight: FontWeight.w500,
                color: isActive ? active : inactive,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

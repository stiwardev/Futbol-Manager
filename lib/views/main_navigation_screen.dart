import 'package:flutter/material.dart';

import 'dashboard/dashboard_screen.dart';
import 'inbox/inbox_screen.dart';
import 'news/club_news_feed_screen.dart';
import 'settings/settings_screen.dart';
import '../core/ui/fm_bottom_nav_bar.dart';
import '../core/navigation/fm_main_nav.dart';

class MainNavigationScreen extends StatefulWidget {
  final int initialTab;
  const MainNavigationScreen({super.key, this.initialTab = 0});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  late int _currentIndex;
  late final PageController _pageController;
  late final List<Widget> _screens;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTab;
    _pageController = PageController(initialPage: widget.initialTab);
    _screens = [
      const DashboardScreen(),
      const InboxScreen(),
      const SizedBox.shrink(),
      const ClubNewsFeedScreen(),
      const SettingsScreen(),
    ];
    // NAV-FIX: escuchar cambios de pestaña externos (FmMainNav.onTabSelected
    // desde sub-pantallas) para volver y cambiar de tab sin recrear el stack.
    FmMainNav.tabIndex.addListener(_onExternalTabChange);
  }

  void _onExternalTabChange() {
    if (!mounted) return;
    final idx = FmMainNav.tabIndex.value;
    if (idx != _currentIndex) {
      setState(() => _currentIndex = idx);
      _pageController.jumpToPage(idx);
    }
  }

  @override
  void dispose() {
    FmMainNav.tabIndex.removeListener(_onExternalTabChange);
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _handleCenterTap() async {
    await FmMainNav.onCenterTap(context);
  }

  void _handleTabSelected(int index) {
    if (index == _currentIndex) return;
    setState(() => _currentIndex = index);
    _pageController.jumpToPage(index);
  }

  void _onPageChanged(int index) {
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: PageView(
        controller: _pageController,
        onPageChanged: _onPageChanged,
        physics: const NeverScrollableScrollPhysics(),
        children: _screens,
      ),
      // Bottom Nav Bar global, visible en todas las tabs
      bottomNavigationBar: FmBottomNavBar(
        currentIndex: _currentIndex,
        onTabSelected: _handleTabSelected,
        onCenterTap: _handleCenterTap,
      ),
    );
  }
}

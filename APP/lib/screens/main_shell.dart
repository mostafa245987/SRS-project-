import 'package:flutter/material.dart';

import '../i18n.dart';
import '../theme/app_theme.dart';
import '../widgets/bottom_nav.dart';
import 'analytics_screen.dart';
import 'dashboard_screen.dart';
import 'maintenance_screen.dart';
import 'settings_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  void _select(int index) => setState(() => _index = index);

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardScreen(onOpenTab: _select),
      const MaintenanceScreen(),
      const AnalyticsScreen(),
      const SettingsScreen(),
    ];

    return Scaffold(
      backgroundColor: context.colors.bg,
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: AppBottomBar(
        index: _index,
        onChanged: _select,
        items: [
          NavItem(Icons.home_outlined, Icons.home_rounded, tr(context, 'home')),
          NavItem(
            Icons.history_rounded,
            Icons.history_rounded,
            tr(context, 'history'),
          ),
          NavItem(
            Icons.bar_chart_rounded,
            Icons.bar_chart_rounded,
            tr(context, 'expenses'),
          ),
          NavItem(
            Icons.settings_outlined,
            Icons.settings_rounded,
            tr(context, 'settings'),
          ),
        ],
      ),
    );
  }
}

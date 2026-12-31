import 'package:flutter/material.dart';

import '../i18n.dart';
import '../screens/admin/admin_operations_screen.dart';
import '../screens/admin/admin_overview_screen.dart';
import '../screens/admin/admin_staff_screen.dart';
import '../screens/parts_screen.dart';
import '../screens/settings_screen.dart';
import '../theme/app_theme.dart';
import '../widgets/bottom_nav.dart';

/// Management workspace for administrators.
class AdminShell extends StatefulWidget {
  const AdminShell({super.key});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _index = 0;

  void _select(int index) => setState(() => _index = index);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('admin_shell'),
      backgroundColor: context.colors.bg,
      body: IndexedStack(
        index: _index,
        children: [
          AdminOverviewScreen(onOpenTab: _select),
          const AdminStaffScreen(),
          const           AdminOperationsScreen(),
          const PartsScreen(mode: PartsMode.admin),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: AppBottomBar(
        index: _index,
        onChanged: _select,
        items: [
          NavItem(
            Icons.space_dashboard_outlined,
            Icons.space_dashboard_rounded,
            tr(context, 'overviewTab'),
          ),
          NavItem(
            Icons.badge_outlined,
            Icons.badge_rounded,
            tr(context, 'staffRoles'),
          ),
          NavItem(
            Icons.tune_outlined,
            Icons.tune_rounded,
            tr(context, 'operations'),
          ),
          NavItem(
            Icons.inventory_2_outlined,
            Icons.inventory_2_rounded,
            tr(context, 'partsTitle'),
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

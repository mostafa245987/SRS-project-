import 'package:flutter/material.dart';

import '../i18n.dart';
import '../screens/booking_screen.dart';
import '../screens/dashboard_screen.dart';
import '../screens/maintenance_screen.dart';
import '../screens/settings_screen.dart';
import '../theme/app_theme.dart';
import '../widgets/bottom_nav.dart';

/// Car-owner workspace. No workshop screens and no technician diagnostics.
class CustomerShell extends StatefulWidget {
  const CustomerShell({super.key});

  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell> {
  int _index = 0;

  void _select(int index) => setState(() => _index = index);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('customer_shell'),
      backgroundColor: context.colors.bg,
      body: IndexedStack(
        index: _index,
        children: [
          DashboardScreen(onOpenTab: _select),
          const MaintenanceScreen(),
          const BookingScreen(),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: AppBottomBar(
        index: _index,
        onChanged: _select,
        items: [
          NavItem(Icons.home_outlined, Icons.home_rounded, tr(context, 'home')),
          NavItem(
            Icons.build_circle_outlined,
            Icons.build_circle_rounded,
            tr(context, 'servicesTab'),
          ),
          NavItem(
            Icons.event_available_outlined,
            Icons.event_available_rounded,
            tr(context, 'booking'),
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

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../screens/advisor/advisor_customers_screen.dart';
import '../screens/advisor/advisor_desk_screen.dart';
import '../screens/advisor/advisor_orders_screen.dart';
import '../screens/parts_screen.dart';
import '../screens/settings_screen.dart';
import '../theme/app_theme.dart';
import '../widgets/bottom_nav.dart';

/// Service-desk workspace for advisors.
class AdvisorShell extends StatefulWidget {
  const AdvisorShell({super.key});

  @override
  State<AdvisorShell> createState() => _AdvisorShellState();
}

class _AdvisorShellState extends State<AdvisorShell> {
  int _index = 0;

  void _select(int index) => setState(() => _index = index);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('advisor_shell'),
      backgroundColor: context.colors.bg,
      body: IndexedStack(
        index: _index,
        children: [
          AdvisorDeskScreen(onOpenTab: _select),
          const AdvisorOrdersScreen(),
          const AdvisorCustomersScreen(),
          const PartsScreen(mode: PartsMode.advisor),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: AppBottomBar(
        index: _index,
        onChanged: _select,
        items: [
          NavItem(
            Icons.storefront_outlined,
            Icons.storefront_rounded,
            tr(context, 'desk'),
          ),
          NavItem(
            Icons.receipt_long_outlined,
            Icons.receipt_long_rounded,
            tr(context, 'orders'),
          ),
          NavItem(
            Icons.groups_outlined,
            Icons.groups_rounded,
            tr(context, 'customers'),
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

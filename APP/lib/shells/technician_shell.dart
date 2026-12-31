import 'package:flutter/material.dart';

import '../i18n.dart';
import '../screens/settings_screen.dart';
import '../screens/technician/tech_diagnostics_screen.dart';
import '../screens/technician/tech_jobs_screen.dart';
import '../screens/technician/tech_workbench_screen.dart';
import '../theme/app_theme.dart';
import '../widgets/bottom_nav.dart';

/// Field-operations workspace for technicians.
class TechnicianShell extends StatefulWidget {
  const TechnicianShell({super.key});

  @override
  State<TechnicianShell> createState() => _TechnicianShellState();
}

class _TechnicianShellState extends State<TechnicianShell> {
  int _index = 0;

  void _select(int index) => setState(() => _index = index);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('technician_shell'),
      backgroundColor: context.colors.bgSoft,
      body: IndexedStack(
        index: _index,
        children: [
          TechnicianWorkbenchScreen(onOpenTab: _select),
          const TechnicianJobsScreen(),
          const TechnicianDiagnosticsScreen(),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: AppBottomBar(
        index: _index,
        onChanged: _select,
        items: [
          NavItem(
            Icons.dashboard_customize_outlined,
            Icons.dashboard_customize_rounded,
            tr(context, 'workbench'),
          ),
          NavItem(
            Icons.assignment_outlined,
            Icons.assignment_rounded,
            tr(context, 'myJobs'),
          ),
          NavItem(
            Icons.memory_outlined,
            Icons.memory_rounded,
            tr(context, 'diagnosticsTab'),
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

import 'package:flutter/material.dart';

import '../api/models.dart';
import '../app_state.dart';
import 'admin_shell.dart';
import 'advisor_shell.dart';
import 'customer_shell.dart';
import 'technician_shell.dart';

/// Routes the signed-in role to its own workspace. No role shares another
/// role's home screen or tab bar.
class RoleShell extends StatelessWidget {
  const RoleShell({super.key});

  @override
  Widget build(BuildContext context) {
    final role = AppScope.of(context).role;
    return switch (role) {
      UserRole.admin => const AdminShell(),
      UserRole.serviceAdvisor => const AdvisorShell(),
      UserRole.technician => const TechnicianShell(),
      UserRole.customer => const CustomerShell(),
    };
  }
}

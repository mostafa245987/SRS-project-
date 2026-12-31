import 'package:flutter/material.dart';

import '../../api/drivecare_api.dart';
import '../../api/models.dart';
import '../../app_state.dart';
import '../../data/demo_staff.dart';
import '../../i18n.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../../widgets/workspace_header.dart';

/// FR-17: staff and role management with strict self-protection.
class AdminStaffScreen extends StatefulWidget {
  const AdminStaffScreen({super.key});

  @override
  State<AdminStaffScreen> createState() => _AdminStaffScreenState();
}

class _AdminStaffScreenState extends State<AdminStaffScreen> {
  bool _loaded = false;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<Employee> _employees = const [];
  int _roleFilter = 0;
  int _statusFilter = 0;
  final _newUsername = TextEditingController();
  final _newPassword = TextEditingController();
  final _newFullName = TextEditingController();
  final _newEmail = TextEditingController();

  @override
  void dispose() {
    _newUsername.dispose();
    _newPassword.dispose();
    _newFullName.dispose();
    _newEmail.dispose();
    super.dispose();
  }

  int get _myUserId => AppScope.of(context).session?.userId ?? 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    _load();
  }

  Future<void> _load() async {
    final state = AppScope.of(context);
    final session = state.sessionGeneration;
    final request = state.requestGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final employees = state.isDemo
          ? DemoStaffData.employees
          : await state.api.fetchEmployees();
      if (!mounted ||
          session != state.sessionGeneration ||
          request != state.requestGeneration) {
        return;
      }
      setState(() => _employees = employees);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = tr(context, 'dataLoadFailed'));
    } finally {
      if (mounted &&
          session == state.sessionGeneration &&
          request == state.requestGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  List<Employee> get _visible {
    return _employees.where((employee) {
      final roleMatch = switch (_roleFilter) {
        1 => employee.role == UserRole.admin,
        2 => employee.role == UserRole.serviceAdvisor,
        3 => employee.role == UserRole.technician,
        4 => employee.role == UserRole.customer,
        _ => true,
      };
      if (!roleMatch) return false;
      return switch (_statusFilter) {
        1 => employee.isActive,
        2 => !employee.isActive,
        _ => true,
      };
    }).toList();
  }

  bool _isSelf(Employee employee) => employee.userId == _myUserId;

  Future<void> _create() async {
    var role = 'TECHNICIAN';
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: StatefulBuilder(
          builder: (context, setSheetState) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr(context, 'createStaff'), style: context.text.titleLarge),
              const SizedBox(height: 12),
              TextField(
                key: const Key('staff_full_name'),
                controller: _newFullName,
                decoration: InputDecoration(hintText: tr(context, 'fullName')),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('staff_username'),
                controller: _newUsername,
                decoration: InputDecoration(
                  hintText: tr(context, 'usernameLabel'),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('staff_password'),
                controller: _newPassword,
                obscureText: true,
                decoration: InputDecoration(
                  hintText: tr(context, 'tempPassword'),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('staff_email'),
                controller: _newEmail,
                decoration: InputDecoration(hintText: tr(context, 'email')),
              ),
              const SizedBox(height: 8),
              DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: role,
                  dropdownColor: context.colors.surface,
                  items: const [
                    DropdownMenuItem(value: 'TECHNICIAN', child: Text('Technician')),
                    DropdownMenuItem(
                      value: 'SERVICE_ADVISOR',
                      child: Text('Service advisor'),
                    ),
                    DropdownMenuItem(value: 'ADMIN', child: Text('Admin')),
                  ],
                  onChanged: (value) =>
                      setSheetState(() => role = value ?? role),
                ),
              ),
              const SizedBox(height: 12),
              GoldButton(
                label: tr(context, 'createStaff'),
                height: 46,
                onTap: () => Navigator.of(context).pop(true),
              ),
            ],
          ),
        ),
      ),
    );
    if (created == true && mounted) {
      await _submitCreate(
        username: _newUsername.text.trim(),
        password: _newPassword.text,
        fullName: _newFullName.text.trim(),
        email: _newEmail.text.trim(),
        role: role,
      );
      _newUsername.clear();
      _newPassword.clear();
      _newFullName.clear();
      _newEmail.clear();
    }
  }

  Future<void> _submitCreate({
    required String username,
    required String password,
    required String fullName,
    required String email,
    required String role,
  }) async {
    final state = AppScope.of(context);
    if (state.isDemo) {
      if (!mounted) return;
      setState(() {
        _employees = [
          ..._employees,
          Employee(
            employeeId: 99,
            userId: 99,
            username: username,
            fullName: fullName,
            role: UserRole.parse(role),
            isActive: true,
            email: email,
          ),
        ];
      });
      showAppSnack(context, tr(context, 'staffCreated'));
      return;
    }
    setState(() => _busy = true);
    try {
      final employee = await state.api.createEmployee(
        username: username,
        password: password,
        fullName: fullName,
        email: email,
        role: role,
      );
      if (!mounted) return;
      setState(() => _employees = [..._employees, employee]);
      showAppSnack(context, tr(context, 'staffCreated'));
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(
        context,
        error.statusCode == 409
            ? tr(context, 'rejectionNotice')
            : error.message,
        icon: Icons.error_outline_rounded,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit(Employee employee) async {
    final self = _isSelf(employee);
    final name = TextEditingController(text: employee.fullName);
    var role = employee.role.dbValue;
    var active = employee.isActive;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: StatefulBuilder(
          builder: (context, setSheetState) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr(context, 'editStaff'), style: context.text.titleLarge),
              const SizedBox(height: 4),
              Text(
                employee.username,
                textDirection: TextDirection.ltr,
                style: context.text.bodySmall,
              ),
              if (self) ...[
                const SizedBox(height: 8),
                Text(
                  tr(context, 'selfProtection'),
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.warning,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                key: const Key('edit_staff_name'),
                controller: name,
                decoration: InputDecoration(hintText: tr(context, 'fullName')),
              ),
              const SizedBox(height: 8),
              DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  key: const Key('edit_staff_role'),
                  isExpanded: true,
                  value: role,
                  dropdownColor: context.colors.surface,
                  onChanged: self
                      ? null
                      : (value) => setSheetState(() => role = value ?? role),
                  items: const [
                    DropdownMenuItem(value: 'ADMIN', child: Text('Admin')),
                    DropdownMenuItem(
                      value: 'SERVICE_ADVISOR',
                      child: Text('Service advisor'),
                    ),
                    DropdownMenuItem(value: 'TECHNICIAN', child: Text('Technician')),
                  ],
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  tr(context, active ? 'activeLabel' : 'inactiveLabel'),
                  style: context.text.bodyMedium,
                ),
                value: active,
                onChanged: self
                    ? null
                    : (value) => setSheetState(() => active = value),
              ),
              const SizedBox(height: 6),
              GoldButton(
                label: tr(context, 'saveAction'),
                height: 46,
                onTap: () => Navigator.of(context).pop(true),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved != true || !mounted) {
      name.dispose();
      return;
    }
    if (self) {
      name.dispose();
      return;
    }
    await _submitUpdate(
      employee: employee,
      fullName: name.text.trim(),
      role: role,
      isActive: active,
    );
    name.dispose();
  }

  Future<void> _submitUpdate({
    required Employee employee,
    required String fullName,
    required String role,
    required bool isActive,
  }) async {
    final state = AppScope.of(context);
    if (state.isDemo) {
      if (!mounted) return;
      setState(() {
        _employees = _employees
            .map(
              (item) => item.employeeId == employee.employeeId
                  ? Employee(
                      employeeId: item.employeeId,
                      userId: item.userId,
                      username: item.username,
                      fullName: fullName,
                      role: UserRole.parse(role),
                      isActive: isActive,
                      email: item.email,
                      phone: item.phone,
                      specialty: item.specialty,
                    )
                  : item,
            )
            .toList();
      });
      showAppSnack(context, tr(context, 'savedMessage'));
      return;
    }
    setState(() => _busy = true);
    try {
      final updated = await state.api.updateEmployee(
        employeeId: employee.employeeId,
        fullName: fullName,
        role: role,
        isActive: isActive,
      );
      if (!mounted) return;
      setState(() {
        _employees = _employees
            .map(
              (item) => item.employeeId == updated.employeeId
                  ? Employee(
                      employeeId: item.employeeId,
                      userId: item.userId,
                      username: item.username,
                      fullName: updated.fullName,
                      role: updated.role,
                      isActive: updated.isActive,
                      email: item.email,
                      phone: item.phone,
                      specialty: item.specialty,
                    )
                  : item,
            )
            .toList();
      });
      showAppSnack(context, tr(context, 'savedMessage'));
    } on ApiException catch (error) {
      if (!mounted) return;
      final rejection = error.statusCode == 400 ||
          error.statusCode == 403 ||
          error.statusCode == 409;
      showAppSnack(
        context,
        rejection ? tr(context, 'rejectionNotice') : error.message,
        icon: Icons.error_outline_rounded,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          const WorkspaceHeader(
            icon: Icons.badge_rounded,
            title: 'Staff & Roles',
            subtitle: 'Account directory',
            trailing: [LiveBadge()],
          ),
          const SizedBox(height: 14),
          PillTabs(
            labels: [
              tr(context, 'roleAll'),
              tr(context, 'roleAdmin'),
              tr(context, 'roleAdvisor'),
              tr(context, 'roleTechnician'),
              tr(context, 'roleCustomer'),
            ],
            index: _roleFilter,
            onChanged: (value) => setState(() => _roleFilter = value),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _statusFilter = i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _statusFilter == i
                            ? c.gold.withValues(alpha: 0.12)
                            : c.surfaceAlt,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _statusFilter == i
                              ? c.gold.withValues(alpha: 0.5)
                              : c.border,
                        ),
                      ),
                      child: Text(
                        [tr(context, 'filterAll'), tr(context, 'activeLabel'), tr(context, 'inactiveLabel')][i],
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _statusFilter == i ? c.gold : c.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          GoldButton(
            label: tr(context, 'addStaff'),
            icon: Icons.person_add_alt_1_rounded,
            height: 46,
            onTap: _busy ? null : _create,
          ),
          const SizedBox(height: 14),
          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.only(top: 24),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_error != null)
            AppCard(
              child: Row(
                children: [
                  Expanded(child: Text(_error!, style: context.text.bodyMedium)),
                  TextButton(onPressed: _load, child: Text(tr(context, 'retry'))),
                ],
              ),
            )
          else
            for (final employee in _visible) ...[
              AppCard(
                key: Key('staff_${employee.employeeId}'),
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    IconTile(
                      icon: _isSelf(employee)
                          ? Icons.person_pin_rounded
                          : Icons.person_outline_rounded,
                      size: 38,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(employee.fullName, style: context.text.titleMedium),
                          const SizedBox(height: 2),
                          Text(
                            '${employee.username} · ${_roleLabel(context, employee.role)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall,
                          ),
                          if (_isSelf(employee))
                            Text(
                              tr(context, 'selfProtectionShort'),
                              style: context.text.labelSmall,
                            ),
                        ],
                      ),
                    ),
                    StatusBadge(
                      label: tr(
                        context,
                        employee.isActive ? 'activeLabel' : 'inactiveLabel',
                      ),
                      tone: employee.isActive
                          ? BadgeTone.positive
                          : BadgeTone.neutral,
                    ),
                    IconButton(
                      key: Key('edit_staff_${employee.employeeId}'),
                      onPressed:
                          (_busy || _isSelf(employee)) ? null : () => _edit(employee),
                      icon: Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: _isSelf(employee) ? c.textSecondary : c.gold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}

String _roleLabel(BuildContext context, UserRole role) => switch (role) {
  UserRole.admin => tr(context, 'roleAdmin'),
  UserRole.serviceAdvisor => tr(context, 'roleAdvisor'),
  UserRole.technician => tr(context, 'roleTechnician'),
  UserRole.customer => tr(context, 'roleCustomer'),
};

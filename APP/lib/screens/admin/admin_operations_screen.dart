import 'package:flutter/material.dart';

import '../../api/drivecare_api.dart';
import '../../api/models.dart';
import '../../app_state.dart';
import '../../data/demo_staff.dart';
import '../../i18n.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../../widgets/workspace_header.dart';

/// Admin operations: service catalogue, staff roster and order overview.
class AdminOperationsScreen extends StatefulWidget {
  const AdminOperationsScreen({super.key});

  @override
  State<AdminOperationsScreen> createState() => _AdminOperationsScreenState();
}

class _AdminOperationsScreenState extends State<AdminOperationsScreen> {
  bool _loaded = false;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<CatalogServiceType> _services = const [];
  List<Employee> _employees = const [];
  AdminOverview? _overview;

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
      final services = state.isDemo
          ? DemoStaffData.adminServiceTypes
          : await state.api.adminServiceTypes();
      final employees = state.isDemo
          ? DemoStaffData.employees
          : await state.api.fetchEmployees();
      final overview = state.isDemo
          ? DemoStaffData.adminOverview
          : await state.api.fetchAdminOverview();
      if (!mounted ||
          session != state.sessionGeneration ||
          request != state.requestGeneration) {
        return;
      }
      setState(() {
        _services = services;
        _employees = employees;
        _overview = overview;
      });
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

  Future<void> _toggleService(CatalogServiceType service) async {
    final state = AppScope.of(context);
    final next = !service.isActive;
    if (state.isDemo) {
      setState(() {
        _services = _services
            .map(
              (item) => item.serviceTypeId == service.serviceTypeId
                  ? CatalogServiceType(
                      serviceTypeId: item.serviceTypeId,
                      name: item.name,
                      price: item.price,
                      isActive: next,
                      description: item.description,
                    )
                  : item,
            )
            .toList();
      });
      return;
    }
    setState(() => _busy = true);
    try {
      await state.api.updateServiceType(
        serviceTypeId: service.serviceTypeId,
        name: service.name,
        standardPrice: service.price,
        isActive: next,
        description: service.description,
      );
      if (!mounted) return;
      await _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, icon: Icons.error_outline_rounded);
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
            icon: Icons.tune_rounded,
            title: 'Operations',
            subtitle: 'Catalogue, roster and orders',
            trailing: [LiveBadge()],
          ),
          const SizedBox(height: 16),
          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.only(top: 30),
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
          else ...[
            SectionHeader(title: tr(context, 'serviceCatalog')),
            const SizedBox(height: 8),
            AppCard(
              padding: const EdgeInsets.all(6),
              child: Column(
                children: [
                  for (final service in _services) ...[
                    ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      title: Text(service.name, style: context.text.titleSmall),
                      subtitle: Text(
                        '${service.price} ${tr(context, 'currencyShort')}',
                        style: context.text.labelSmall,
                      ),
                      trailing: Switch.adaptive(
                        key: Key('service_toggle_${service.serviceTypeId}'),
                        value: service.isActive,
                        onChanged: _busy ? null : (_) => _toggleService(service),
                      ),
                    ),
                    if (service != _services.last)
                      Divider(color: c.border, height: 1),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            SectionHeader(title: tr(context, 'staffRoster')),
            const SizedBox(height: 8),
            AppCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  for (final employee in _employees) ...[
                    Row(
                      children: [
                        Icon(
                          Icons.circle,
                          size: 8,
                          color: employee.isActive ? c.positive : c.textSecondary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${employee.fullName} · ${_roleLabel(context, employee.role)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodyMedium,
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
                      ],
                    ),
                    if (employee != _employees.last)
                      Divider(color: c.border, height: 18),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            SectionHeader(title: tr(context, 'orders')),
            const SizedBox(height: 8),
            if (_overview != null)
              Row(
                children: [
                  _Count(
                    label: tr(context, 'stPending'),
                    value: _overview!.count(JobStatus.pending),
                  ),
                  const SizedBox(width: 8),
                  _Count(
                    label: tr(context, 'stInService'),
                    value: _overview!.count(JobStatus.inService),
                  ),
                  const SizedBox(width: 8),
                  _Count(
                    label: tr(context, 'stWaiting'),
                    value: _overview!.count(JobStatus.waitingForParts),
                  ),
                  const SizedBox(width: 8),
                  _Count(
                    label: tr(context, 'stCompleted'),
                    value: _overview!.count(JobStatus.completed),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.label, required this.value});
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: c.surfaceAlt,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.border),
        ),
        child: Column(
          children: [
            Text(
              '$value',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: c.gold,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelSmall,
            ),
          ],
        ),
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

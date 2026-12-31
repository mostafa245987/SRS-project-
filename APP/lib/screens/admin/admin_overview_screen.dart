import 'package:flutter/material.dart';

import '../../api/models.dart';
import '../../app_state.dart';
import '../../data/demo_staff.dart';
import '../../i18n.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../../widgets/workspace_header.dart';

/// FR-17: management overview built only from real backend data.
class AdminOverviewScreen extends StatefulWidget {
  const AdminOverviewScreen({super.key, required this.onOpenTab});

  final ValueChanged<int> onOpenTab;

  @override
  State<AdminOverviewScreen> createState() => _AdminOverviewScreenState();
}

class _AdminOverviewScreenState extends State<AdminOverviewScreen> {
  bool _loaded = false;
  bool _loading = true;
  String? _error;
  AdminOverview? _overview;
  int _activeStaff = 0;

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
      final overview = state.isDemo
          ? DemoStaffData.adminOverview
          : await state.api.fetchAdminOverview();
      final employees = state.isDemo
          ? DemoStaffData.employees
          : await state.api.fetchEmployees();
      if (!mounted ||
          session != state.sessionGeneration ||
          request != state.requestGeneration) {
        return;
      }
      setState(() {
        _overview = overview;
        _activeStaff = employees.where((item) => item.isActive).length;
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

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final overview = _overview;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: [
            const WorkspaceHeader(
              icon: Icons.space_dashboard_rounded,
              title: 'Overview',
              subtitle: 'Workshop operations',
              trailing: [LiveBadge()],
            ),
            const SizedBox(height: 18),
            if (_loading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.only(top: 40),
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
            else if (overview != null) ...[
              Row(
                children: [
                  _Kpi(
                    label: tr(context, 'kpiOpenOrders'),
                    value: overview.openOrders,
                    icon: Icons.folder_open_rounded,
                  ),
                  const SizedBox(width: 10),
                  _Kpi(
                    label: tr(context, 'kpiPending'),
                    value: overview.count(JobStatus.pending),
                    icon: Icons.hourglass_empty_rounded,
                  ),
                  const SizedBox(width: 10),
                  _Kpi(
                    label: tr(context, 'kpiInService'),
                    value: overview.count(JobStatus.inService),
                    icon: Icons.build_circle_rounded,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _Kpi(
                    label: tr(context, 'kpiAwaitingParts'),
                    value: overview.count(JobStatus.waitingForParts),
                    icon: Icons.inventory_2_outlined,
                  ),
                  const SizedBox(width: 10),
                  _Kpi(
                    label: tr(context, 'kpiCompleted'),
                    value: overview.count(JobStatus.completed),
                    icon: Icons.check_circle_outline_rounded,
                  ),
                  const SizedBox(width: 10),
                  _Kpi(
                    label: tr(context, 'kpiActiveStaff'),
                    value: _activeStaff,
                    icon: Icons.people_outline_rounded,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              SectionHeader(title: tr(context, 'quickServices')),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _QuickAction(
                      icon: Icons.person_add_alt_1_rounded,
                      label: tr(context, 'addStaff'),
                      onTap: () => widget.onOpenTab(1),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _QuickAction(
                      icon: Icons.manage_accounts_rounded,
                      label: tr(context, 'manageRoles'),
                      onTap: () => widget.onOpenTab(1),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _QuickAction(
                      icon: Icons.receipt_long_rounded,
                      label: tr(context, 'viewOrders'),
                      onTap: () => widget.onOpenTab(2),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              SectionHeader(title: tr(context, 'overdueOrders')),
              const SizedBox(height: 8),
              if (overview.overdueOrders.isEmpty)
                AppCard(
                  child: Text(
                    tr(context, 'noOverdue'),
                    style: context.text.bodyMedium,
                  ),
                )
              else
                for (final order in overview.overdueOrders) ...[
                  AppCard(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        IconTile(
                          icon: Icons.warning_amber_rounded,
                          size: 38,
                          color: c.warning,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                order.orderNumber,
                                textDirection: TextDirection.ltr,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: c.gold,
                                ),
                              ),
                              Text(
                                '${order.customerName} · ${order.vehicleName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.bodySmall,
                              ),
                              if (order.estimatedCompletionLabel != null)
                                Text(
                                  order.estimatedCompletionLabel!,
                                  style: context.text.labelSmall,
                                ),
                            ],
                          ),
                        ),
                        StatusBadge(
                          label: tr(context, 'overdue'),
                          tone: BadgeTone.danger,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              const SizedBox(height: 10),
              SectionHeader(title: tr(context, 'lowStock')),
              const SizedBox(height: 8),
              if (overview.lowStockParts.isEmpty)
                AppCard(
                  child: Text(tr(context, 'noItems'), style: context.text.bodyMedium),
                )
              else
                AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      for (final part in overview.lowStockParts) ...[
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(part.name, style: context.text.titleSmall),
                                  Text(
                                    part.partNumber,
                                    textDirection: TextDirection.ltr,
                                    style: context.text.labelSmall,
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '${part.quantityInStock} / ${part.reorderLevel}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: c.danger,
                              ),
                            ),
                          ],
                        ),
                        if (part != overview.lowStockParts.last)
                          Divider(color: c.border, height: 20),
                      ],
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({required this.label, required this.value, required this.icon});
  final String label;
  final int value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Expanded(
      child: AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 16, color: c.gold),
            const SizedBox(height: 8),
            Text(
              '$value',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 2,
              style: context.text.labelSmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.icon, required this.label, this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      child: Column(
        children: [
          Icon(icon, size: 22, color: c.gold),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              height: 1.35,
              fontWeight: FontWeight.w600,
              color: c.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../api/models.dart';
import '../../app_state.dart';
import '../../data/demo_staff.dart';
import '../../i18n.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../../widgets/workspace_header.dart';
import 'tech_job_detail_screen.dart';

/// Technician home: queue summary, quick actions and the priority job.
class TechnicianWorkbenchScreen extends StatefulWidget {
  const TechnicianWorkbenchScreen({super.key, required this.onOpenTab});

  final ValueChanged<int> onOpenTab;

  @override
  State<TechnicianWorkbenchScreen> createState() =>
      _TechnicianWorkbenchScreenState();
}

class _TechnicianWorkbenchScreenState extends State<TechnicianWorkbenchScreen> {
  bool _loaded = false;
  bool _loading = true;
  List<TechOrder> _orders = const [];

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
    try {
      final orders = state.isDemo
          ? DemoStaffData.techOrders
          : await state.api.fetchTechnicianOrders();
      if (!mounted ||
          session != state.sessionGeneration ||
          request != state.requestGeneration) {
        return;
      }
      setState(() => _orders = orders);
    } catch (_) {
      // Keep the last good list.
    } finally {
      if (mounted &&
          session == state.sessionGeneration &&
          request == state.requestGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  TechOrder? get _priority {
    for (final order in _orders) {
      if (order.status == JobStatus.inService) return order;
    }
    for (final order in _orders) {
      if (order.status == JobStatus.waitingForParts) return order;
    }
    return _orders.isEmpty ? null : _orders.first;
  }

  Future<void> _open(TechOrder order) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TechJobDetailScreen(
          serviceOrderId: order.serviceOrderId,
          orderNumber: order.orderNumber,
        ),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final state = AppScope.of(context);
    final active = _orders.where((order) => order.isActive).length;
    final waiting = _orders
        .where((order) => order.status == JobStatus.waitingForParts)
        .length;
    final done = _orders.where((order) => order.isClosed).length;
    final priority = _priority;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          WorkspaceHeader(
            icon: Icons.engineering_rounded,
            title: '${tr(context, 'greetingName').split(',').first}, ${state.displayName}',
            subtitle: '${tr(context, 'workbench')} · ${tr(context, _roleKey())}',
            trailing: const [LiveBadge()],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              color: c.surfaceAlt,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: c.border),
            ),
            child: Row(
              children: [
                _Stat(value: '$active', label: tr(context, 'activeJobs')),
                _Divider(),
                _Stat(value: '$waiting', label: tr(context, 'kpiAwaitingParts')),
                _Divider(),
                _Stat(value: '$done', label: tr(context, 'completedJobs')),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SectionHeader(title: tr(context, 'quickServices')),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _QuickTile(
                  icon: Icons.play_circle_outline_rounded,
                  label: tr(context, 'openJob'),
                  onTap: priority == null ? null : () => _open(priority),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickTile(
                  icon: Icons.memory_rounded,
                  label: tr(context, 'runDiagnosticsAction'),
                  onTap: () => widget.onOpenTab(2),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickTile(
                  icon: Icons.edit_note_rounded,
                  label: tr(context, 'addNotesAction'),
                  onTap: priority == null ? null : () => _open(priority),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SectionHeader(title: tr(context, 'currentJob')),
          const SizedBox(height: 8),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (priority == null)
            AppCard(child: Text(tr(context, 'noJobs'), style: context.text.bodyMedium))
          else
            AppCard(
              key: const Key('priority_job'),
              goldBorder: true,
              onTap: () => _open(priority),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        priority.orderNumber,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: c.gold,
                        ),
                      ),
                      const Spacer(),
                      StatusBadge(
                        label: tr(context, _statusKey(priority.status)),
                        tone: priority.status == JobStatus.inService
                            ? BadgeTone.gold
                            : BadgeTone.warning,
                        dot: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(priority.vehicleName, style: context.text.titleLarge),
                  const SizedBox(height: 2),
                  Text(
                    priority.plateNumber,
                    textDirection: TextDirection.ltr,
                    style: context.text.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    priority.reportedProblem,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodyMedium,
                  ),
                  if (priority.estimatedCompletionLabel != null) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(Icons.schedule_rounded, size: 14, color: c.textSecondary),
                        const SizedBox(width: 6),
                        Text(
                          '${tr(context, 'estimatedReady')}: ${priority.estimatedCompletionLabel}',
                          style: context.text.bodySmall,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          if (waiting > 0) ...[
            const SizedBox(height: 16),
            AppCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, size: 20, color: c.warning),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '$waiting ${tr(context, 'kpiAwaitingParts')}',
                      style: context.text.titleSmall,
                    ),
                  ),
                  TextButton(
                    onPressed: () => widget.onOpenTab(1),
                    child: Text(tr(context, 'viewAll')),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _roleKey() => switch (AppScope.of(context).role) {
    UserRole.technician => 'roleTechnician',
    UserRole.serviceAdvisor => 'roleAdvisor',
    UserRole.admin => 'roleAdmin',
    UserRole.customer => 'roleCustomer',
  };
}

String _statusKey(JobStatus status) => switch (status) {
  JobStatus.pending => 'stPending',
  JobStatus.inService => 'stInService',
  JobStatus.waitingForParts => 'stWaiting',
  JobStatus.completed => 'stCompleted',
  JobStatus.delivered => 'stDelivered',
  JobStatus.cancelled => 'stCancelled',
};

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: c.gold,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: context.text.labelSmall,
          ),
        ],
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 30,
    color: context.colors.border,
  );
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({required this.icon, required this.label, this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      onTap: onTap,
      child: Column(
        children: [
          Icon(icon, size: 22, color: onTap == null ? c.textSecondary : c.gold),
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

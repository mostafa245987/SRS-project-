import 'package:flutter/material.dart';

import '../../api/models.dart';
import '../../app_state.dart';
import '../../data/demo_staff.dart';
import '../../i18n.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../../widgets/workspace_header.dart';
import 'tech_job_detail_screen.dart';

/// FR-08: the technician's assigned work-order list.
class TechnicianJobsScreen extends StatefulWidget {
  const TechnicianJobsScreen({super.key});

  @override
  State<TechnicianJobsScreen> createState() => _TechnicianJobsScreenState();
}

class _TechnicianJobsScreenState extends State<TechnicianJobsScreen> {
  bool _loaded = false;
  bool _loading = true;
  String? _error;
  List<TechOrder> _orders = const [];
  int _filter = 0;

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

  List<TechOrder> get _visible => switch (_filter) {
    1 => _orders.where((order) => !order.isClosed).toList(),
    2 => _orders.where((order) => order.isClosed).toList(),
    _ => _orders,
  };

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
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          const WorkspaceHeader(
            icon: Icons.assignment_rounded,
            title: 'My Jobs',
            subtitle: 'Assigned work orders',
            trailing: [LiveBadge()],
          ),
          const SizedBox(height: 16),
          PillTabs(
            labels: [
              tr(context, 'filterAll'),
              tr(context, 'activeJobs'),
              tr(context, 'completedJobs'),
            ],
            index: _filter,
            onChanged: (value) => setState(() => _filter = value),
          ),
          const SizedBox(height: 16),
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: Center(child: CircularProgressIndicator()),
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
          else if (_visible.isEmpty)
            AppCard(
              child: Text(tr(context, 'noJobs'), style: context.text.bodyMedium),
            )
          else
            for (final order in _visible) ...[
              _JobCard(order: order, onTap: () => _open(order)),
              const SizedBox(height: 10),
            ],
          if (!_loading && _visible.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '${_visible.length} ${tr(context, 'orders').toLowerCase()}',
              style: TextStyle(fontSize: 10.5, color: c.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

class _JobCard extends StatelessWidget {
  const _JobCard({required this.order, required this.onTap});

  final TechOrder order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      key: Key('tech_job_${order.serviceOrderId}'),
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                order.orderNumber,
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: c.gold,
                ),
              ),
              const Spacer(),
              StatusBadge(
                label: tr(context, _statusKey(order.status)),
                tone: _statusTone(order.status),
                dot: true,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(order.vehicleName, style: context.text.titleMedium),
          const SizedBox(height: 2),
          Text(
            order.plateNumber,
            textDirection: TextDirection.ltr,
            style: context.text.bodySmall,
          ),
          const SizedBox(height: 6),
          Text(
            order.reportedProblem,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodyMedium,
          ),
        ],
      ),
    );
  }
}

String _statusKey(JobStatus status) => switch (status) {
  JobStatus.pending => 'stPending',
  JobStatus.inService => 'stInService',
  JobStatus.waitingForParts => 'stWaiting',
  JobStatus.completed => 'stCompleted',
  JobStatus.delivered => 'stDelivered',
  JobStatus.cancelled => 'stCancelled',
};

BadgeTone _statusTone(JobStatus status) => switch (status) {
  JobStatus.pending => BadgeTone.warning,
  JobStatus.inService => BadgeTone.gold,
  JobStatus.waitingForParts => BadgeTone.danger,
  JobStatus.completed || JobStatus.delivered => BadgeTone.positive,
  JobStatus.cancelled => BadgeTone.neutral,
};

/// Shared by the job detail screen.
String techStatusKey(JobStatus status) => _statusKey(status);
BadgeTone techStatusTone(JobStatus status) => _statusTone(status);

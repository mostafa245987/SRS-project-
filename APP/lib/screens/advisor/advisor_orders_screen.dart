import 'package:flutter/material.dart';

import '../../api/models.dart';
import '../../app_state.dart';
import '../../data/demo_staff.dart';
import '../../i18n.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../../widgets/workspace_header.dart';
import 'advisor_order_detail_screen.dart';

class AdvisorOrdersScreen extends StatefulWidget {
  const AdvisorOrdersScreen({super.key});

  @override
  State<AdvisorOrdersScreen> createState() => _AdvisorOrdersScreenState();
}

class _AdvisorOrdersScreenState extends State<AdvisorOrdersScreen> {
  bool _loaded = false;
  bool _loading = true;
  String? _error;
  List<AdvisorOrder> _orders = const [];
  int _filter = 0;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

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
          ? DemoStaffData.advisorOrders
          : await state.api.fetchAdvisorOrders();
      if (!mounted ||
          session != state.sessionGeneration ||
          request != state.requestGeneration) {
        return;
      }
      setState(() => _orders = orders);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = tr(context, 'ordersLoadFailed'));
    } finally {
      if (mounted &&
          session == state.sessionGeneration &&
          request == state.requestGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  List<AdvisorOrder> get _visible {
    final query = _search.text.trim().toLowerCase();
    return _orders.where((order) {
      final matchesFilter = switch (_filter) {
        1 => order.status == JobStatus.pending ||
            order.status == JobStatus.inService ||
            order.status == JobStatus.waitingForParts,
        2 => order.status == JobStatus.completed ||
            order.status == JobStatus.delivered,
        _ => true,
      };
      if (!matchesFilter) return false;
      if (query.isEmpty) return true;
      return order.orderNumber.toLowerCase().contains(query) ||
          order.customerName.toLowerCase().contains(query) ||
          order.plateNumber.toLowerCase().contains(query) ||
          order.vehicleName.toLowerCase().contains(query);
    }).toList();
  }

  Future<void> _open(AdvisorOrder order) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AdvisorOrderDetailScreen(order: order),
      ),
    );
    if (changed == true && mounted) _load();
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
            icon: Icons.receipt_long_rounded,
            title: 'Orders',
            subtitle: 'Dispatch & order management',
            trailing: [LiveBadge()],
          ),
          const SizedBox(height: 14),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            child: TextField(
              key: const Key('order_search'),
              controller: _search,
              style: context.text.bodyMedium,
              decoration: InputDecoration(
                hintText: tr(context, 'searchOrders'),
                border: InputBorder.none,
                prefixIcon: Icon(Icons.search_rounded, size: 18, color: c.gold),
              ),
            ),
          ),
          const SizedBox(height: 12),
          PillTabs(
            labels: [
              tr(context, 'filterAll'),
              tr(context, 'filterActive'),
              tr(context, 'filterCompleted'),
            ],
            index: _filter,
            onChanged: (value) => setState(() => _filter = value),
          ),
          const SizedBox(height: 14),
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
          else if (_visible.isEmpty)
            AppCard(
              child: Text(tr(context, 'noItems'), style: context.text.bodyMedium),
            )
          else
            for (final order in _visible) ...[
              AppCard(
                key: Key('advisor_order_${order.serviceOrderId}'),
                padding: const EdgeInsets.all(14),
                onTap: () => _open(order),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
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
                        const Spacer(),
                        StatusBadge(
                          label: tr(context, _statusKey(order.status)),
                          tone: _statusTone(order.status),
                          dot: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(order.customerName, style: context.text.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      '${order.vehicleName} · ${order.plateNumber}',
                      textDirection: TextDirection.ltr,
                      style: context.text.bodySmall,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.build_circle_outlined, size: 13, color: c.textSecondary),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            order.reportedProblem,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.engineering_outlined, size: 13, color: c.textSecondary),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            order.assignedTechnicianName ??
                                tr(context, 'unassigned'),
                            style: context.text.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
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

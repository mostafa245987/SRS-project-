import 'package:flutter/material.dart';

import '../api/drivecare_api.dart';
import '../api/models.dart';
import '../app_state.dart';
import '../i18n.dart';
import '../theme/app_theme.dart';
import '../widgets/ui.dart';

/// Customer-safe order details. Only fields the API returns to a customer are
/// read here: no work logs, inspection findings, work notes or payment notes.
class OrderDetailsScreen extends StatefulWidget {
  const OrderDetailsScreen({super.key, required this.orderId});

  final int orderId;

  @override
  State<OrderDetailsScreen> createState() => _OrderDetailsScreenState();
}

class _OrderDetailsScreenState extends State<OrderDetailsScreen> {
  CustomerOrderDetails? _details;
  bool _loading = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final state = AppScope.of(context);
    final generation = state.sessionGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final details = await state.loadOrderDetails(widget.orderId);
      if (!mounted || generation != state.sessionGeneration) return;
      setState(() {
        _details = details;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != state.sessionGeneration) return;
      setState(() {
        _error = tr(context, 'orderLoadFailed');
        _loading = false;
      });
    }
  }

  Future<void> _decide(String decision) async {
    final state = AppScope.of(context);
    final estimate = _details?.estimate;
    if (estimate == null || _submitting || !state.isLive) return;
    final generation = state.sessionGeneration;
    setState(() => _submitting = true);
    try {
      await state.api.decideEstimate(
        serviceOrderId: widget.orderId,
        versionNumber: estimate.versionNumber,
        versionHash: estimate.versionHash,
        decision: decision,
      );
      if (!mounted || generation != state.sessionGeneration) return;
      showAppSnack(
        context,
        tr(
          context,
          decision == 'APPROVED' ? 'decisionApproved' : 'decisionDeclined',
        ),
        icon: Icons.check_circle_outline_rounded,
      );
      await _load();
    } on ApiException catch (error) {
      if (!mounted || generation != state.sessionGeneration) return;
      showAppSnack(context, error.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted && generation == state.sessionGeneration) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _cancel() async {
    final state = AppScope.of(context);
    if (!state.isLive || _submitting) return;
    final generation = state.sessionGeneration;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr(context, 'cancelOrder')),
        content: Text(tr(context, 'signOutConfirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(tr(context, 'cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              tr(context, 'confirm'),
              style: TextStyle(
                color: context.colors.danger,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || generation != state.sessionGeneration) {
      return;
    }
    setState(() => _submitting = true);
    try {
      await state.api.cancelOrder(
        serviceOrderId: widget.orderId,
        reason: 'Cancelled from the app',
      );
      if (!mounted || generation != state.sessionGeneration) return;
      await _load();
    } on ApiException catch (error) {
      if (!mounted || generation != state.sessionGeneration) return;
      showAppSnack(context, error.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted && generation == state.sessionGeneration) {
        setState(() => _submitting = false);
      }
    }
  }

  static String _statusLabel(BuildContext context, JobStatus status) {
    return switch (status) {
      JobStatus.pending => tr(context, 'stPending'),
      JobStatus.inService => tr(context, 'stInService'),
      JobStatus.waitingForParts => tr(context, 'stWaiting'),
      JobStatus.completed => tr(context, 'stCompleted'),
      JobStatus.delivered => tr(context, 'stDelivered'),
      JobStatus.cancelled => tr(context, 'stCancelled'),
    };
  }

  static int _stageIndex(JobStatus status) {
    return switch (status) {
      JobStatus.pending => 0,
      JobStatus.inService || JobStatus.waitingForParts => 1,
      JobStatus.completed => 2,
      JobStatus.delivered => 3,
      JobStatus.cancelled => 0,
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final state = AppScope.of(context);
    final details = _details;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: ListView(
          key: const Key('order_details'),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          children: [
            PageHeader(
              title: tr(context, 'orderDetailsTitle'),
              subtitle: details?.orderNumber.isNotEmpty == true
                  ? details!.orderNumber
                  : null,
              actions: [
                StatusBadge(
                  label: tr(
                    context,
                    state.isLive ? 'liveBadge' : 'demoBadge',
                  ),
                  tone: state.isLive ? BadgeTone.positive : BadgeTone.warning,
                  dot: true,
                ),
              ],
            ),
            if (!state.isLive)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  tr(context, 'demoNoNetwork'),
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: c.warning,
                  ),
                ),
              ),
            const SizedBox(height: 16),
            if (_loading && details == null)
              AppCard(
                child: Center(
                  child: Text(
                    tr(context, 'loadingDetails'),
                    style: context.text.bodyMedium,
                  ),
                ),
              )
            else if (_error != null && details == null)
              AppCard(
                child: Column(
                  children: [
                    Text(_error!, style: context.text.bodyMedium),
                    const SizedBox(height: 10),
                    SoftButton(
                      label: tr(context, 'retry'),
                      icon: Icons.refresh_rounded,
                      onTap: _load,
                    ),
                  ],
                ),
              )
            else if (details != null) ...[
              _statusCard(context, details),
              const SizedBox(height: 12),
              _vehicleCard(context, details),
              if (details.reportedProblem != null) ...[
                const SizedBox(height: 12),
                _textCard(
                  context,
                  tr(context, 'customerProblem'),
                  details.reportedProblem!,
                  Icons.report_problem_outlined,
                ),
              ],
              if (details.waitingReasonLabel != null) ...[
                const SizedBox(height: 12),
                _textCard(
                  context,
                  tr(context, 'stWaiting'),
                  details.waitingReasonLabel!,
                  Icons.hourglass_bottom_rounded,
                ),
              ],
              if (details.cancellationReason != null) ...[
                const SizedBox(height: 12),
                _textCard(
                  context,
                  tr(context, 'cancelledNotice'),
                  details.cancellationReason!,
                  Icons.cancel_outlined,
                ),
              ],
              const SizedBox(height: 12),
              _estimateCard(context, details, state),
              if (state.role == UserRole.serviceAdvisor)
                _cancelButton(context, details),
            ],
          ],
        ),
      ),
    );
  }

  Widget _statusCard(BuildContext context, CustomerOrderDetails details) {
    final c = context.colors;
    final stage = _stageIndex(details.status);
    final stages = [
      tr(context, 'stPending'),
      tr(context, 'stInService'),
      tr(context, 'stCompleted'),
      tr(context, 'stDelivered'),
    ];
    return AppCard(
      goldBorder: true,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr(context, 'statusLabel'),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: c.textSecondary,
                  ),
                ),
              ),
              StatusBadge(
                label: _statusLabel(context, details.status),
                tone: details.status == JobStatus.cancelled
                    ? BadgeTone.danger
                    : BadgeTone.gold,
                dot: true,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            details.statusSummary,
            key: const Key('order_status'),
            style: TextStyle(
              fontSize: 12.5,
              height: 1.5,
              fontWeight: FontWeight.w500,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < stages.length; i++) ...[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 5,
                        decoration: BoxDecoration(
                          color: i <= stage
                              ? c.gold
                              : c.surfaceAlt,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        stages[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: i <= stage
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: i <= stage ? c.textPrimary : c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (i != stages.length - 1) const SizedBox(width: 5),
              ],
            ],
          ),
          if (details.estimatedCompletionLabel != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.schedule_rounded, size: 15, color: c.gold),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    tr(context, 'estimatedReady'),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: c.textSecondary,
                    ),
                  ),
                ),
                Text(
                  details.estimatedCompletionLabel!,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: c.textPrimary,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _vehicleCard(BuildContext context, CustomerOrderDetails details) {
    final c = context.colors;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          IconTile(icon: Icons.directions_car_filled_rounded, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  details.vehicleName,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${details.plateNumber} · '
                  '${details.currentOdometerKm} km',
                  style: context.text.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _textCard(
    BuildContext context,
    String label,
    String body,
    IconData icon,
  ) {
    final c = context.colors;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: c.gold),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: c.textSecondary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  body,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    fontWeight: FontWeight.w500,
                    color: c.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _estimateCard(
    BuildContext context,
    CustomerOrderDetails details,
    AppState state,
  ) {
    final c = context.colors;
    final estimate = details.estimate;
    if (estimate == null) {
      return AppCard(
        padding: const EdgeInsets.all(14),
        child: Text(
          tr(context, 'estimateNotAvailable'),
          style: context.text.bodyMedium,
        ),
      );
    }
    final canDecide =
        details.canDecideEstimate && state.isLive && !_submitting;
    return AppCard(
      key: const Key('order_estimate'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr(context, 'estimateTitle'),
                  style: context.text.titleMedium,
                ),
              ),
              if (estimate.decision != null)
                StatusBadge(
                  label: estimate.decision == 'APPROVED'
                      ? tr(context, 'approve')
                      : tr(context, 'decline'),
                  tone: estimate.decision == 'APPROVED'
                      ? BadgeTone.positive
                      : BadgeTone.danger,
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (final item in estimate.items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      item.description,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    '${estimate.currency} ${item.lineTotal}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          Divider(color: c.border, height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  tr(context, 'totalLabel'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
              ),
              Text(
                '${estimate.currency} ${estimate.total}',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: c.gold,
                ),
              ),
            ],
          ),
          if (estimate.customerNotes != null) ...[
            const SizedBox(height: 6),
            Text(estimate.customerNotes!, style: context.text.bodySmall),
          ],
          if (canDecide) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: GoldButton(
                    key: const Key('order_approve'),
                    label: tr(context, 'approve'),
                    height: 44,
                    busy: _submitting,
                    onTap: () => _decide('APPROVED'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SoftButton(
                    key: const Key('order_decline'),
                    label: tr(context, 'decline'),
                    height: 44,
                    onTap: _submitting ? null : () => _decide('DECLINED'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _cancelButton(BuildContext context, CustomerOrderDetails details) {
    const cancellable = {
      JobStatus.pending,
      JobStatus.inService,
      JobStatus.waitingForParts,
    };
    if (!cancellable.contains(details.status)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: SoftButton(
        key: const Key('order_cancel'),
        label: tr(context, 'cancelOrder'),
        icon: Icons.cancel_outlined,
        onTap: _submitting ? null : _cancel,
      ),
    );
  }
}

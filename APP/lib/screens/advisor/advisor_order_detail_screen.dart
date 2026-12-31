import 'package:flutter/material.dart';

import '../../api/drivecare_api.dart';
import '../../api/models.dart';
import '../../app_state.dart';
import '../../data/demo_staff.dart';
import '../../i18n.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui.dart';

/// Advisor view of one order. Uses only advisor endpoints:
/// PUT /service-orders/:id/assignment, PATCH /estimated-completion and
/// POST /service-orders/:id/cancel.
class AdvisorOrderDetailScreen extends StatefulWidget {
  const AdvisorOrderDetailScreen({super.key, required this.order});

  final AdvisorOrder order;

  @override
  State<AdvisorOrderDetailScreen> createState() =>
      _AdvisorOrderDetailScreenState();
}

class _AdvisorOrderDetailScreenState extends State<AdvisorOrderDetailScreen> {
  bool _loaded = false;
  bool _busy = false;
  List<TechnicianSummary> _technicians = const [];
  int? _selectedTechnician;
  bool _changed = false;
  final TextEditingController _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    _loadTechnicians();
  }

  Future<void> _loadTechnicians() async {
    final state = AppScope.of(context);
    final session = state.sessionGeneration;
    final request = state.requestGeneration;
    try {
      final list = state.isDemo
          ? DemoStaffData.technicians
          : await state.api.advisorTechnicians();
      if (!mounted ||
          session != state.sessionGeneration ||
          request != state.requestGeneration) {
        return;
      }
      setState(() {
        _technicians = list;
        _selectedTechnician =
            widget.order.assignedTechnicianId ??
            (list.isEmpty ? null : list.first.employeeId);
      });
    } catch (_) {
      // The picker stays empty. The rest of the card still works.
    }
  }

  Future<void> _assign() async {
    final technicianId = _selectedTechnician;
    if (technicianId == null) return;
    final state = AppScope.of(context);
    if (state.isDemo) {
      showAppSnack(context, tr(context, 'jobUpdated'));
      return;
    }
    setState(() => _busy = true);
    try {
      await state.api.assignTechnician(
        serviceOrderId: widget.order.serviceOrderId,
        technicianId: technicianId,
      );
      if (!mounted) return;
      _changed = true;
      showAppSnack(context, tr(context, 'jobUpdated'));
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _updateEta() async {
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 60)),
      initialDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 17, minute: 0),
    );
    if (time == null || !mounted) return;
    final when = DateTime(
      picked.year,
      picked.month,
      picked.day,
      time.hour,
      time.minute,
    );
    final state = AppScope.of(context);
    if (state.isDemo) {
      showAppSnack(context, tr(context, 'etaUpdated'));
      return;
    }
    setState(() => _busy = true);
    try {
      await state.api.updateEstimatedCompletion(
        serviceOrderId: widget.order.serviceOrderId,
        isoUtc: when.toUtc().toIso8601String(),
      );
      if (!mounted) return;
      _changed = true;
      showAppSnack(context, tr(context, 'etaUpdated'));
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    _reason.clear();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr(context, 'cancelConfirmTitle')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr(context, 'cancelConfirmBody')),
            const SizedBox(height: 12),
            TextField(
              key: const Key('cancel_reason'),
              controller: _reason,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: tr(context, 'cancellationReason'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(tr(context, 'back')),
          ),
          TextButton(
            key: const Key('confirm_cancel'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              tr(context, 'cancelOrder'),
              style: TextStyle(
                color: context.colors.danger,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (_reason.text.trim().isEmpty) {
      showAppSnack(
        context,
        tr(context, 'reasonRequired'),
        icon: Icons.info_outline_rounded,
      );
      return;
    }
    final state = AppScope.of(context);
    if (state.isDemo) {
      showAppSnack(context, tr(context, 'orderCancelled'));
      Navigator.of(context).pop(true);
      return;
    }
    setState(() => _busy = true);
    try {
      await state.api.cancelOrder(
        serviceOrderId: widget.order.serviceOrderId,
        reason: _reason.text.trim(),
      );
      if (!mounted) return;
      showAppSnack(context, tr(context, 'orderCancelled'));
      Navigator.of(context).pop(true);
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
    final order = widget.order;
    final canAssign = order.status == JobStatus.pending;
    final canCancel = order.status == JobStatus.pending ||
        order.status == JobStatus.inService ||
        order.status == JobStatus.waitingForParts;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: c.bg,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            children: [
              PageHeader(
                title: tr(context, 'orders'),
                subtitle: order.orderNumber,
              ),
              const SizedBox(height: 16),
              AppCard(
                goldBorder: true,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            order.vehicleName,
                            style: context.text.titleLarge,
                          ),
                        ),
                        StatusBadge(
                          label: tr(context, _statusKey(order.status)),
                          tone: _statusTone(order.status),
                          dot: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      order.plateNumber,
                      textDirection: TextDirection.ltr,
                      style: context.text.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    _InfoRow(label: tr(context, 'customers'), value: order.customerName),
                    _InfoRow(
                      label: tr(context, 'customerProblem'),
                      value: order.reportedProblem,
                    ),
                    _InfoRow(
                      label: tr(context, 'technicianLabel'),
                      value: order.assignedTechnicianName ?? tr(context, 'unassigned'),
                    ),
                    if (order.estimatedCompletionLabel != null)
                      _InfoRow(
                        label: tr(context, 'estimatedCompletionLabel'),
                        value: order.estimatedCompletionLabel!,
                      ),
                  ],
                ),
              ),
              if (canAssign) ...[
                const SizedBox(height: 16),
                SectionHeader(title: tr(context, 'assignTechnician')),
                const SizedBox(height: 8),
                AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          key: const Key('technician_picker'),
                          isExpanded: true,
                          value: _selectedTechnician,
                          dropdownColor: c.surface,
                          hint: Text(tr(context, 'unassigned')),
                          items: [
                            for (final technician in _technicians)
                              DropdownMenuItem(
                                value: technician.employeeId,
                                child: Text(
                                  technician.fullName,
                                  style: context.text.bodyMedium,
                                ),
                              ),
                          ],
                          onChanged: (value) =>
                              setState(() => _selectedTechnician = value),
                        ),
                      ),
                      const SizedBox(height: 10),
                      GoldButton(
                        label: tr(context, 'assignAction'),
                        icon: Icons.engineering_rounded,
                        height: 44,
                        busy: _busy,
                        onTap: _assign,
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              AppCard(
                padding: const EdgeInsets.all(14),
                onTap: _updateEta,
                child: Row(
                  children: [
                    IconTile(icon: Icons.schedule_rounded, size: 38),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        tr(context, 'updateEta'),
                        style: context.text.titleMedium,
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: c.textSecondary),
                  ],
                ),
              ),
              if (canCancel) ...[
                const SizedBox(height: 10),
                AppCard(
                  onTap: _busy ? null : _cancel,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.cancel_outlined, size: 17, color: c.danger),
                      const SizedBox(width: 8),
                      Text(
                        tr(context, 'cancelOrder'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: c.danger,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 108,
            child: Text(label, style: context.text.bodySmall),
          ),
          Expanded(
            child: Text(value, style: context.text.titleSmall),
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

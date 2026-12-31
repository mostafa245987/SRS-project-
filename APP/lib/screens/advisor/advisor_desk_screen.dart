import 'package:flutter/material.dart';

import '../../api/models.dart';
import '../../app_state.dart';
import '../../data/demo_staff.dart';
import '../../i18n.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../../widgets/workspace_header.dart';

/// Advisor home: pipeline, quick actions and today's appointments.
class AdvisorDeskScreen extends StatefulWidget {
  const AdvisorDeskScreen({super.key, required this.onOpenTab});

  final ValueChanged<int> onOpenTab;

  @override
  State<AdvisorDeskScreen> createState() => _AdvisorDeskScreenState();
}

class _AdvisorDeskScreenState extends State<AdvisorDeskScreen> {
  bool _loaded = false;
  bool _loading = true;
  List<AdvisorOrder> _orders = const [];
  List<Appointment> _appointments = const [];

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
          ? DemoStaffData.advisorOrders
          : await state.api.fetchAdvisorOrders();
      final appointments = state.isDemo
          ? DemoStaffData.appointments
          : await state.api.appointments();
      if (!mounted ||
          session != state.sessionGeneration ||
          request != state.requestGeneration) {
        return;
      }
      setState(() {
        _orders = orders;
        _appointments = appointments;
      });
    } catch (_) {
      // Keep the last good data.
    } finally {
      if (mounted &&
          session == state.sessionGeneration &&
          request == state.requestGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  int _count(List<JobStatus> statuses) =>
      _orders.where((order) => statuses.contains(order.status)).length;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final state = AppScope.of(context);
    final today = DateTime.now();
    final todayAppointments = _appointments.where((appointment) {
      final when = DateTime.tryParse(appointment.requestedDateTimeIso);
      if (when == null) return false;
      final local = when.toLocal();
      return local.year == today.year &&
          local.month == today.month &&
          local.day == today.day;
    }).toList();
    final shown = todayAppointments.isEmpty
        ? _appointments.take(2).toList()
        : todayAppointments;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          WorkspaceHeader(
            icon: Icons.storefront_rounded,
            title: '${tr(context, 'desk')} · ${state.displayName}',
            subtitle: tr(context, 'pipeline'),
            trailing: const [LiveBadge()],
          ),
          const SizedBox(height: 18),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else ...[
            Row(
              children: [
                Expanded(
                  child: _PipelineCard(
                    label: tr(context, 'checkedIn'),
                    value: _count([JobStatus.pending]),
                    tone: BadgeTone.warning,
                    onTap: () => widget.onOpenTab(1),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _PipelineCard(
                    label: tr(context, 'stInService'),
                    value: _count([JobStatus.inService]),
                    tone: BadgeTone.gold,
                    onTap: () => widget.onOpenTab(1),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _PipelineCard(
                    label: tr(context, 'awaitingApproval'),
                    value: _count([JobStatus.waitingForParts]),
                    tone: BadgeTone.danger,
                    onTap: () => widget.onOpenTab(1),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _PipelineCard(
                    label: tr(context, 'readyPickup'),
                    value: _count([
                      JobStatus.completed,
                      JobStatus.delivered,
                    ]),
                    tone: BadgeTone.positive,
                    onTap: () => widget.onOpenTab(1),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 18),
          SectionHeader(title: tr(context, 'quickServices')),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _QuickAction(
                  icon: Icons.event_available_rounded,
                  label: tr(context, 'newBooking'),
                  onTap: () => widget.onOpenTab(2),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickAction(
                  icon: Icons.engineering_outlined,
                  label: tr(context, 'assignTechnician'),
                  onTap: () => widget.onOpenTab(1),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickAction(
                  icon: Icons.person_search_rounded,
                  label: tr(context, 'customerLookup'),
                  onTap: () => widget.onOpenTab(2),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SectionHeader(title: tr(context, 'todayAppointments')),
          const SizedBox(height: 8),
          if (shown.isEmpty)
            AppCard(
              child: Text(
                tr(context, 'noAppointmentsToday'),
                style: context.text.bodyMedium,
              ),
            )
          else
            for (final appointment in shown) ...[
              AppCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    IconTile(icon: Icons.schedule_rounded, size: 38),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            appointment.appointmentNumber,
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: c.gold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            appointment.vehicleName ??
                                appointment.plateNumber ??
                                '',
                            style: context.text.titleSmall,
                          ),
                          Text(
                            appointment.requestedServices.join(', '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    StatusBadge(
                      label: appointment.status,
                      tone: BadgeTone.neutral,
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

class _PipelineCard extends StatelessWidget {
  const _PipelineCard({
    required this.label,
    required this.value,
    required this.tone,
    required this.onTap,
  });

  final String label;
  final int value;
  final BadgeTone tone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = switch (tone) {
      BadgeTone.warning => c.warning,
      BadgeTone.danger => c.danger,
      BadgeTone.positive => c.positive,
      _ => c.gold,
    };
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 5,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '$value',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 2,
            style: context.text.bodySmall,
          ),
        ],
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

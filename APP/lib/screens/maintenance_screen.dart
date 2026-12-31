import 'package:flutter/material.dart';

import '../api/models.dart';
import '../app_state.dart';
import '../data/drivecare_data.dart';
import '../i18n.dart';
import '../theme/app_theme.dart';
import '../widgets/ui.dart';
import 'order_details_screen.dart';

class MaintenanceScreen extends StatefulWidget {
  const MaintenanceScreen({super.key});

  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          Text(
            tr(context, 'maintenanceTitle'),
            style: context.text.headlineSmall,
          ),
          const SizedBox(height: 3),
          Text(
            tr(context, 'maintenanceSubtitle'),
            style: context.text.bodyMedium,
          ),
          const SizedBox(height: 18),
          PillTabs(
            labels: [
              tr(context, 'upcoming'),
              tr(context, 'history'),
              tr(context, 'expenses'),
            ],
            index: _tab,
            onChanged: (value) => setState(() => _tab = value),
          ),
          const SizedBox(height: 16),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            switchInCurve: Curves.easeOut,
            child: switch (_tab) {
              0 => _upcoming(context),
              1 => _history(context),
              _ => _expenses(context),
            },
          ),
          if (_tab == 0) ...[
            const SizedBox(height: 16),
            AppCard(
              gradient: LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [c.gold.withValues(alpha: 0.18), c.surface],
              ),
              goldBorder: true,
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr(context, 'estimatedCost'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: c.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          trArgs(context, 'itemsCount', {'n': '4'}),
                          style: TextStyle(
                            fontSize: 10.5,
                            color: c.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '\$260',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary,
                          letterSpacing: -0.5,
                        ),
                      ),
                      Text(
                        tr(context, 'forNextVisit'),
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color: c.gold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            GoldButton(
              label: tr(context, 'bookNow'),
              icon: Icons.event_available_rounded,
              height: 48,
              onTap: () => Navigator.of(context).pushNamed('/booking'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _upcoming(BuildContext context) {
    final c = context.colors;
    final state = AppScope.of(context);
    final appointment = state.upcomingAppointment;
    final order = state.activeOrder;
    return Column(
      key: const ValueKey('upcoming'),
      children: [
        if (order != null) ...[
          AppCard(
            goldBorder: true,
            padding: const EdgeInsets.all(14),
            onTap: order.serviceOrderId == null
                ? null
                : () => _openOrder(context, order.serviceOrderId!),
            child: Row(
              children: [
                IconTile(icon: Icons.build_circle_outlined, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${tr(context, 'activeServiceOrder')} · ${order.orderNumber}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        order.statusSummary.isEmpty
                            ? _statusName(context, order.status)
                            : order.statusSummary,
                        style: TextStyle(
                          fontSize: 10.5,
                          height: 1.4,
                          fontWeight: FontWeight.w500,
                          color: c.textSecondary,
                        ),
                      ),
                      if (order.estimatedCompletionLabel != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          '${tr(context, 'estimatedReady')}: ${order.estimatedCompletionLabel}',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: c.gold,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                StatusBadge(
                  label: _statusName(context, order.status),
                  tone: BadgeTone.gold,
                  dot: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (appointment != null) ...[
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                IconTile(icon: Icons.event_available_rounded, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${tr(context, 'upcomingAppointment')} · ${appointment.appointmentNumber}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        appointment.requestedServices.isEmpty
                            ? tr(context, 'scheduled')
                            : appointment.requestedServices.join(' · '),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                          color: c.textSecondary,
                        ),
                      ),
                      if (appointment.requestedDateTimeIso.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          _dateLabel(context, appointment.requestedDateTimeIso),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: c.gold,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                StatusBadge(
                  label: tr(context, 'scheduled'),
                  tone: BadgeTone.gold,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        for (final item in DriveCareData.maintenance) ...[
          AppCard(
            padding: const EdgeInsets.all(14),
            highlighted: item.status == ServiceStatus.overdue,
            onTap: () => Navigator.of(context).pushNamed('/booking'),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconTile(
                  icon: item.icon,
                  color: item.status == ServiceStatus.overdue
                      ? c.warning
                      : c.gold,
                  size: 40,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(context, item.titleKey),
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.35,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tr(context, item.subtitleKey),
                        style: TextStyle(
                          fontSize: 10,
                          color: c.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          StatusBadge(
                            label: switch (item.status) {
                              ServiceStatus.overdue => tr(context, 'overdue'),
                              ServiceStatus.dueSoon => tr(context, 'dueSoon'),
                              ServiceStatus.scheduled => tr(
                                context,
                                'scheduled',
                              ),
                              ServiceStatus.completed => tr(
                                context,
                                'completed',
                              ),
                            },
                            tone: switch (item.status) {
                              ServiceStatus.overdue => BadgeTone.danger,
                              ServiceStatus.dueSoon => BadgeTone.warning,
                              _ => BadgeTone.neutral,
                            },
                            dot: true,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              '${tr(context, 'dueIn')} ${item.due}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                                color: c.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '\$${item.cost}',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Icon(
                      Directionality.of(context) == TextDirection.rtl
                          ? Icons.chevron_left_rounded
                          : Icons.chevron_right_rounded,
                      size: 18,
                      color: c.textSecondary,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _history(BuildContext context) {
    final c = context.colors;
    final state = AppScope.of(context);
    if (state.history.isNotEmpty) {
      return Column(
        key: const ValueKey('history'),
        children: [
          for (final visit in state.history) ...[
            AppCard(
              padding: const EdgeInsets.all(14),
              onTap: visit.serviceOrderId == null
                  ? null
                  : () => _openOrder(context, visit.serviceOrderId!),
              child: Row(
                children: [
                  IconTile(
                    icon: visit.status == JobStatus.delivered ||
                            visit.status == JobStatus.completed
                        ? Icons.check_rounded
                        : Icons.build_circle_outlined,
                    color: visit.status == JobStatus.cancelled
                        ? c.danger
                        : c.positive,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          visit.services.isEmpty
                              ? visit.orderNumber
                              : visit.services.join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.35,
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          visit.receivedAtIso.isEmpty
                              ? visit.orderNumber
                              : _dateLabel(context, visit.receivedAtIso),
                          style: TextStyle(
                            fontSize: 10.5,
                            color: c.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        visit.total.isEmpty ? '—' : visit.total,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      StatusBadge(
                        label: _statusName(context, visit.status),
                        tone: visit.status == JobStatus.cancelled
                            ? BadgeTone.danger
                            : BadgeTone.positive,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
      );
    }
    return Column(
      key: const ValueKey('history'),
      children: [
        for (final item in DriveCareData.history) ...[
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                IconTile(icon: Icons.check_rounded, color: c.positive),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(context, item.titleKey),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tr(context, item.whenKey),
                        style: TextStyle(
                          fontSize: 10.5,
                          color: c.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '\$${item.cost}',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    StatusBadge(
                      label: tr(context, 'completed'),
                      tone: BadgeTone.positive,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  void _openOrder(BuildContext context, int orderId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrderDetailsScreen(orderId: orderId),
      ),
    );
  }

  static String _dateLabel(BuildContext context, String iso) {
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return iso;
    return MaterialLocalizations.of(context).formatMediumDate(parsed.toLocal());
  }

  static String _statusName(BuildContext context, JobStatus status) {
    return switch (status) {
      JobStatus.pending => tr(context, 'stPending'),
      JobStatus.inService => tr(context, 'stInService'),
      JobStatus.waitingForParts => tr(context, 'stWaiting'),
      JobStatus.completed => tr(context, 'stCompleted'),
      JobStatus.delivered => tr(context, 'stDelivered'),
      JobStatus.cancelled => tr(context, 'stCancelled'),
    };
  }

  Widget _expenses(BuildContext context) {
    final c = context.colors;
    final rows = [
      ('fuel', 420, Icons.local_gas_station_rounded),
      ('maintenanceLabel', 260, Icons.build_circle_outlined),
      ('insurance', 180, Icons.shield_outlined),
    ];
    return Column(
      key: const ValueKey('expenses'),
      children: [
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      Icon(rows[i].$3, size: 17, color: c.gold),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          tr(context, rows[i].$1),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        '\$${rows[i].$2}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (i != rows.length - 1) Divider(color: c.border, height: 1),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        AppCard(
          highlighted: true,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  tr(context, 'maintenanceTotal'),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
              ),
              Text(
                '\$860',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: c.gold,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../api/models.dart';
import '../app_state.dart';
import '../i18n.dart';
import '../theme/app_theme.dart';
import '../widgets/brand_logo.dart';
import '../widgets/gauges.dart';
import '../widgets/ui.dart';
import 'order_details_screen.dart';
import 'vehicle_health_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, required this.onOpenTab});

  final ValueChanged<int> onOpenTab;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final state = AppScope.of(context);
    final vehicle = state.vehicle;
    final health = state.healthFor(vehicle);
    final score = health.score;
    final order = state.activeOrder;
    final appointment = state.upcomingAppointment;
    final connection = state.isLive ? 'liveBadge' : 'demoBadge';

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        children: [
          Row(
            children: [
              const BrandMark(size: 40),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      trArgs(context, 'greetingName', {
                        'name': state.displayName,
                      }),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                      ),
                    ),
                    Row(
                      children: [
                        Text(
                          vehicle == null
                              ? tr(context, 'carYear')
                              : '${vehicle.displayName} · ${vehicle.plateNumber}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                            color: c.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                            color: c.positive,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            state.loading
                                ? tr(context, 'loadingData')
                                : tr(context, connection),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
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
              RoundIconButton(
                icon: Icons.notifications_none_rounded,
                badge: state.unreadNotifications > 0,
                tooltip: tr(context, 'notifications'),
                onTap: () => _showNotifications(context, state),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Center(
            child: Text(
              tr(context, 'vehicleHealth'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                color: c.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 2),
          AppCard(
            padding: EdgeInsets.zero,
            radius: 22,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: SizedBox(
                height: 288,
                child: Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    Positioned(
                      top: 4,
                      child: HealthGauge(
                        percent: score.toDouble(),
                        size: 262,
                        center: const SizedBox.shrink(),
                      ),
                    ),
                    Positioned(
                      top: 52,
                      left: 0,
                      right: 0,
                      child: Column(
                        children: [
                          Text(
                            '$score%',
                            style: TextStyle(
                              fontSize: 40,
                              height: 1,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1,
                              color: c.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            tr(context, health.labelKey),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: c.gold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      bottom: 2,
                      left: 26,
                      right: 26,
                      child: const FeatheredCar(height: 142),
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: RoundIconButton(
                        key: const Key('edit_health'),
                        icon: Icons.tune_rounded,
                        tooltip: tr(context, 'editHealth'),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const VehicleHealthScreen(),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _MetricCard(
                  icon: Icons.local_gas_station_rounded,
                  value: '${health.fuelPercent.round()}%',
                  label: tr(context, 'fuel'),
                  tone: c.gold,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricCard(
                  icon: Icons.battery_charging_full_rounded,
                  value: '${health.batteryVolts.toStringAsFixed(1)}V',
                  label: tr(context, 'battery'),
                  tone: c.positive,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricCard(
                  icon: Icons.tire_repair_rounded,
                  value: '${health.tirePsi.round()} PSI',
                  label: tr(context, 'tirePressure'),
                  tone: c.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          AppCard(
            padding: const EdgeInsets.all(14),
            onTap: () => _openOrderOrBooking(context, state),
            child: Row(
              children: [
                IconTile(icon: Icons.oil_barrel_rounded),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        order != null
                            ? '${tr(context, 'activeServiceOrder')} · ${order.orderNumber}'
                            : appointment != null
                            ? tr(context, 'upcomingAppointment')
                            : tr(context, 'nextService'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        order != null
                            ? order.statusSummary
                            : appointment != null
                            ? appointment.requestedServices.isEmpty
                                  ? appointment.appointmentNumber
                                  : appointment.requestedServices.join(' · ')
                            : tr(context, 'nextServiceDesc'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: c.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    StatusBadge(
                      label: order != null
                          ? _statusLabel(context, order.status)
                          : appointment != null
                          ? tr(context, 'scheduled')
                          : tr(context, 'inKm'),
                      tone: order != null || appointment != null
                          ? BadgeTone.gold
                          : BadgeTone.warning,
                      dot: true,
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
          if (order?.estimatedCompletionLabel != null) ...[
            const SizedBox(height: 10),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(Icons.schedule_rounded, size: 16, color: c.gold),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr(context, 'estimatedReady'),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                  Text(
                    order!.estimatedCompletionLabel!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          SectionHeader(title: tr(context, 'quickServices')),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _QuickAction(
                  icon: Icons.history_rounded,
                  label: tr(context, 'history'),
                  onTap: () => onOpenTab(1),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickAction(
                  icon: Icons.support_agent_rounded,
                  label: tr(context, 'assistant'),
                  tone: c.gold,
                  onTap: () => Navigator.of(context).pushNamed('/assistant'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickAction(
                  icon: Icons.event_available_rounded,
                  label: tr(context, 'booking'),
                  onTap: () => Navigator.of(context).pushNamed('/booking'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickAction(
                  icon: Icons.insights_rounded,
                  label: tr(context, 'analytics'),
                  onTap: () => onOpenTab(2),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppCard(
            padding: const EdgeInsets.all(14),
            onTap: () => Navigator.of(context).pushNamed('/roadside'),
            child: Row(
              children: [
                IconTile(icon: Icons.support_agent_rounded, color: c.danger),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(context, 'roadsideTitle'),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tr(context, 'roadsideSubtitle'),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                          color: c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Directionality.of(context) == TextDirection.rtl
                      ? Icons.chevron_left_rounded
                      : Icons.chevron_right_rounded,
                  size: 18,
                  color: c.textSecondary,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openOrderOrBooking(BuildContext context, AppState state) {
    final orderId = state.activeOrder?.serviceOrderId;
    if (orderId != null) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => OrderDetailsScreen(orderId: orderId),
        ),
      );
      return;
    }
    Navigator.of(context).pushNamed('/booking');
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

  void _showNotifications(BuildContext context, AppState state) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final c = sheetContext.colors;
        final items = state.notifications;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(sheetContext, 'notifications'),
                  style: sheetContext.text.titleLarge,
                ),
                const SizedBox(height: 12),
                if (items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Text(
                      state.isLive
                          ? tr(sheetContext, 'noData')
                          : tr(sheetContext, 'noItems'),
                      style: sheetContext.text.bodyMedium,
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          Divider(color: c.border, height: 1),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            item.isRead
                                ? Icons.notifications_none_rounded
                                : Icons.notifications_active_rounded,
                            color: item.isRead ? c.textSecondary : c.gold,
                            size: 20,
                          ),
                          title: Text(
                            item.title,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: item.isRead
                                  ? FontWeight.w600
                                  : FontWeight.w700,
                              color: c.textPrimary,
                            ),
                          ),
                          subtitle: item.body.isEmpty
                              ? null
                              : Text(
                                  item.body,
                                  style: sheetContext.text.bodySmall,
                                ),
                          onTap: item.isRead
                              ? null
                              : () => state.markNotificationRead(
                                  item.notificationId,
                                ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.value,
    required this.label,
    required this.tone,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: tone),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 1,
            textDirection: TextDirection.ltr,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: c.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.tone,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = tone ?? c.gold;
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 6),
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(height: 7),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              color: c.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

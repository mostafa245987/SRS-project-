import 'package:flutter/material.dart';

import '../api/models.dart';
import '../app_state.dart';
import '../data/drivecare_data.dart';
import '../i18n.dart';
import '../theme/app_theme.dart';
import '../widgets/ui.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  int _tab = 0;

  void _showReport() {
    final c = context.colors;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.description_outlined, color: c.gold, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr(context, 'detailedReport'),
                    style: context.text.titleLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(tr(context, 'reportBody'), style: context.text.bodyLarge),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: GoldButton(
                label: tr(context, 'done'),
                onTap: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Sums the real service totals per month for the last six months.
  List<double>? _monthlyTotals(List<HistoryVisit> history) {
    if (history.isEmpty) return null;
    final now = DateTime.now();
    final months = <DateTime>[for (var i = 5; i >= 0; i--) DateTime(now.year, now.month - i)];
    final values = List<double>.filled(6, 0);
    var found = false;
    for (final visit in history) {
      final date = DateTime.tryParse(visit.receivedAtIso);
      final amount = double.tryParse(visit.total);
      if (date == null || amount == null) continue;
      final index = months.indexWhere(
        (month) => month.year == date.year && month.month == date.month,
      );
      if (index == -1) continue;
      values[index] += amount;
      found = true;
    }
    return found ? values : null;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final state = AppScope.of(context);
    final liveTotals = _monthlyTotals(state.history);
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          Text(
            tr(context, 'analyticsTitle'),
            style: context.text.headlineSmall,
          ),
          const SizedBox(height: 3),
          Text(
            tr(context, 'betterThanLast'),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: c.gold,
            ),
          ),
          const SizedBox(height: 16),
          PillTabs(
            labels: [tr(context, 'overview'), tr(context, 'expenses')],
            index: _tab,
            onChanged: (value) => setState(() => _tab = value),
          ),
          const SizedBox(height: 14),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: _tab == 0 ? _overviewCards(context) : _expenseCards(context),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr(context, 'drivingEfficiency'),
                        style: context.text.titleMedium,
                      ),
                    ),
                    Text(
                      '88',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: c.gold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  tr(context, 'ecoDriving'),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: c.positive,
                  ),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 0.88),
                    duration: const Duration(milliseconds: 1000),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, _) => LinearProgressIndicator(
                      value: value,
                      minHeight: 8,
                      backgroundColor: c.surfaceAlt,
                      valueColor: AlwaysStoppedAnimation(c.gold),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text('0', style: context.text.bodySmall),
                    const Spacer(),
                    Text('100', style: context.text.bodySmall),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr(context, 'monthlyExpenses'),
                        style: context.text.titleMedium,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: c.gold.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        tr(context, 'thisYear'),
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: c.gold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                GoldBarChart(
                  values: liveTotals ?? DriveCareData.monthlyExpenses,
                  labels: liveTotals == null
                      ? [
                          for (final month in DriveCareData.expenseMonths)
                            monthName(context, month + 1),
                        ]
                      : [
                          for (var i = 5; i >= 0; i--)
                            monthName(
                              context,
                              DateTime(
                                DateTime.now().year,
                                DateTime.now().month - i,
                              ).month,
                            ),
                        ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 13,
                      color: c.textSecondary,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      tr(context, 'expenseAverage'),
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr(context, 'mileageTracking'),
                        style: context.text.titleMedium,
                      ),
                    ),
                    Text(
                      state.vehicle == null
                          ? '1,465 km'
                          : '${state.vehicle!.currentOdometerKm} km',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 0.74),
                    duration: const Duration(milliseconds: 1000),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, _) => LinearProgressIndicator(
                      value: value,
                      minHeight: 8,
                      backgroundColor: c.surfaceAlt,
                      valueColor: AlwaysStoppedAnimation(c.gold),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr(context, 'distanceMonth'),
                        style: context.text.bodySmall,
                      ),
                    ),
                    Text(
                      '${tr(context, 'lastService')}: ${tr(context, 'threeMonths')}',
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SoftButton(
            label: tr(context, 'detailedReport'),
            icon: Icons.insert_chart_outlined_rounded,
            onTap: _showReport,
            height: 48,
          ),
        ],
      ),
    );
  }

  Widget _overviewCards(BuildContext context) {
    final c = context.colors;
    return Row(
      key: const ValueKey('overview'),
      children: [
        Expanded(
          child: AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.local_gas_station_rounded,
                      size: 15,
                      color: c.gold,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        tr(context, 'fuel'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '32.8',
                      style: TextStyle(
                        fontSize: 22,
                        height: 1,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text('l/100km', style: context.text.bodySmall),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Sparkline(points: DriveCareData.fuelTrend, color: c.gold),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.battery_charging_full_rounded,
                      size: 15,
                      color: c.positive,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        tr(context, 'evBattery'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '5.15',
                      style: TextStyle(
                        fontSize: 22,
                        height: 1,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text('kWh', style: context.text.bodySmall),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Sparkline(
                  points: DriveCareData.batteryTrend,
                  color: c.positive,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _expenseCards(BuildContext context) {
    final c = context.colors;
    final rows = [
      ('fuel', 420, Icons.local_gas_station_rounded),
      ('maintenanceLabel', 260, Icons.build_circle_outlined),
      ('insurance', 180, Icons.shield_outlined),
    ];
    return AppCard(
      key: const ValueKey('expenses'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 13),
              child: Row(
                children: [
                  IconTile(icon: rows[i].$3, size: 34),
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
                      fontSize: 13.5,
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
    );
  }
}

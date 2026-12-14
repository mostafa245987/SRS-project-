import '../styles/strings.dart';

import 'package:flutter/material.dart';

import '../styles/app_theme.dart';
import '../styles/customer_home_appearance.dart';
import '../utils/app_enums.dart';

class WorkshopMetrics extends StatelessWidget {
  const WorkshopMetrics({
    super.key,
    required this.counts,
    required this.overdue,
    required this.lowStock,
  });
  final Map<String, int> counts;
  final int overdue, lowStock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final stats = [
      (
        'All orders',
        counts.values.fold<int>(0, (a, b) => a + b),
        Icons.assignment_outlined,
        CustomerHomeAppearance.of(context).accent,
      ),
      (
        'In service',
        counts['IN_SERVICE'] ?? 0,
        Icons.build_outlined,
        CustomerHomeAppearance.of(context).inServiceFg,
      ),
      (
        'Overdue jobs',
        overdue,
        Icons.schedule_outlined,
        CustomerHomeAppearance.of(context).error,
      ),
      (
        'Inventory alerts',
        lowStock,
        Icons.inventory_2_outlined,
        CustomerHomeAppearance.of(context).amberFg,
      ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final paired =
            box.maxWidth >= MediaQuery.textScalerOf(context).scale(332);
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (label, value, icon, color) in stats)
              Container(
                width: paired ? (box.maxWidth - 10) / 2 : box.maxWidth,
                decoration: CustomerHomeAppearance.of(context).panel,
                padding: const EdgeInsets.all(14),
                child: Semantics(
                  container: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              context.tr('$value'),
                              style: theme.headlineSmall?.copyWith(
                                fontFeatures: AppTheme.figures,
                                color: CustomerHomeAppearance.of(context)
                                    .accent,
                              ),
                            ),
                          ),
                          Icon(icon, color: color, size: 22),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        context.tr(label),
                        style: theme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: CustomerHomeAppearance.of(context).muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class JobDistribution extends StatelessWidget {
  const JobDistribution({super.key, required this.counts});
  final Map<String, int> counts;
  Color _color(BuildContext context, String key) => switch (key) {
    'IN_SERVICE' => CustomerHomeAppearance.of(context).inServiceFg,
    'WAITING_FOR_PARTS' => AppTheme.priorityAmberStrip,
    'COMPLETED' => CustomerHomeAppearance.of(context).emeraldFg,
    'DELIVERED' => CustomerHomeAppearance.of(context).deliveredFg,
    'CANCELLED' => AppTheme.statusDotCancelled,
    _ => const Color(0xFF94A3B8),
  };
  @override
  Widget build(BuildContext context) {
    final total = counts.values.fold<int>(0, (a, b) => a + b);
    final theme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.tr('Jobs by Status'), style: theme.titleMedium),
        const SizedBox(height: 14),
        if (total == 0)
          Text(context.tr('No orders yet.'), style: theme.bodyMedium)
        else ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 12,
              child: Row(
                key: const Key('job_distribution_bar'),
                children: [
                  for (final e in counts.entries)
                    if (e.value > 0)
                      Expanded(
                        flex: e.value,
                        child: ColoredBox(
                          color: _color(context, e.key),
                          child: const SizedBox.expand(),
                        ),
                      ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final e in counts.entries)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: MergeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.only(top: 6, end: 8),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: _color(context, e.key),
                          shape: BoxShape.circle,
                        ),
                        child: const SizedBox.square(dimension: 9),
                      ),
                    ),
                    Expanded(
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 8,
                        runSpacing: 3,
                        children: [
                          Text(
                            context.tr(
                              JobStatus.values
                                      .where((s) => s.dbValue == e.key)
                                      .firstOrNull
                                      ?.label ??
                                  e.key.replaceAll('_', ' '),
                            ),
                            style: theme.bodyMedium,
                          ),
                          Text(
                            context.tr(
                              '${e.value}  ·  ${(100 * e.value / total).toStringAsFixed(1)}%',
                            ),
                            style: theme.bodyMedium?.copyWith(
                              color: CustomerHomeAppearance.of(context).accent,
                              fontWeight: FontWeight.w600,
                              fontFeatures: AppTheme.figures,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

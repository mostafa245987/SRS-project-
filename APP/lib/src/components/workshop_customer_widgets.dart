import '../styles/strings.dart';

import 'package:flutter/material.dart';

import '../styles/customer_home_appearance.dart';

/// Shared customer-workspace surface. The caller supplies the real content.
class WorkshopPanel extends StatelessWidget {
  const WorkshopPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
    decoration: CustomerHomeAppearance.of(context).panel,
    padding: padding,
    child: child,
  );
}

class WorkshopFact {
  const WorkshopFact(
    this.icon,
    this.label,
    this.value, {
    this.onTap,
    this.isAction = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;
  final bool isAction;
}

/// Puts facts in a compact strip, then reflows at narrow or large-text widths.
/// Values wrap instead of being clipped or scaled down.
class WorkshopFactStrip extends StatelessWidget {
  const WorkshopFactStrip({super.key, required this.facts});

  final List<WorkshopFact> facts;

  @override
  Widget build(BuildContext context) {
    if (facts.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, bounds) {
        final large = MediaQuery.textScalerOf(context).scale(14) >= 20;
        final columns = bounds.maxWidth >= (large ? 420 : 300)
            ? 3
            : (bounds.maxWidth >= 232 ? 2 : 1);
        return Column(
          children: [
            for (var offset = 0; offset < facts.length; offset += columns) ...[
              if (offset > 0) const SizedBox(height: 6),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (
                      var i = offset;
                      i < facts.length && i < offset + columns;
                      i++
                    ) ...[
                      if (i > offset) const SizedBox(width: 6),
                      Expanded(child: _WorkshopFactTile(fact: facts[i])),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _WorkshopFactTile extends StatelessWidget {
  const _WorkshopFactTile({required this.fact});
  final WorkshopFact fact;

  @override
  Widget build(BuildContext context) {
    final p = CustomerHomeAppearance.of(context);
    final text = Theme.of(context).textTheme;
    const radius = BorderRadius.all(Radius.circular(10));
    final tile = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
      decoration: BoxDecoration(
        border: Border.all(color: p.border),
        borderRadius: radius,
        color: p.surface,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(fact.icon, size: 16, color: p.accent),
              if (fact.isAction && fact.onTap != null) ...[
                const Spacer(),
                Icon(Icons.expand_more_rounded, size: 16, color: p.muted),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            context.tr(fact.label),
            style: text.labelSmall?.copyWith(color: p.muted),
          ),
          const SizedBox(height: 2),
          Text(
            fact.label == 'Odometer' ? context.tr(fact.value) : fact.value,
            textDirection: TextDirection.ltr,
            style: text.labelLarge?.copyWith(
              color: p.text,
              fontSize: fact.label == 'Work order' ? 12 : null,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
    if (!fact.isAction) return tile;
    return Semantics(
      button: true,
      enabled: fact.onTap != null,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: fact.onTap,
          borderRadius: radius,
          child: Ink(
            decoration: tile.decoration,
            padding: tile.padding,
            child: tile.child,
          ),
        ),
      ),
    );
  }
}

String formatWorkshopDistance(int km) {
  final grouped = km.toString().replaceAll(
    RegExp(r'(?<=\d)(?=(\d{3})+(?!\d))'),
    ',',
  );
  return '$grouped km';
}

import '../styles/strings.dart';

import 'package:flutter/material.dart';

import '../utils/app_enums.dart';
import '../styles/customer_home_appearance.dart';

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});

  final JobStatus status;

  @override
  Widget build(BuildContext context) {
    final (foreground, background) = switch (status) {
      JobStatus.pending => (
        CustomerHomeAppearance.of(context).muted,
        CustomerHomeAppearance.of(context).inset,
      ),
      JobStatus.waitingForParts => (
        CustomerHomeAppearance.of(context).amberFg,
        CustomerHomeAppearance.of(context).amberBg,
      ),
      JobStatus.inService => (
        CustomerHomeAppearance.of(context).inServiceFg,
        CustomerHomeAppearance.of(context).inServiceBg,
      ),
      JobStatus.completed => (
        CustomerHomeAppearance.of(context).emeraldFg,
        CustomerHomeAppearance.of(context).emeraldBg,
      ),
      JobStatus.delivered => (
        CustomerHomeAppearance.of(context).deliveredFg,
        CustomerHomeAppearance.of(context).deliveredBg,
      ),
      JobStatus.cancelled => (
        CustomerHomeAppearance.of(context).error,
        CustomerHomeAppearance.of(context).errorSurface,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        context.tr(status.label),
        style: TextStyle(
          color: foreground,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}

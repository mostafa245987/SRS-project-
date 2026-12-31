import 'package:flutter/material.dart';

import '../app_state.dart';
import '../i18n.dart';
import '../theme/app_theme.dart';
import 'ui.dart';

/// Header used by the technician, advisor and admin workspaces. It keeps the
/// same card geometry and type scale as the customer screens.
class WorkspaceHeader extends StatelessWidget {
  const WorkspaceHeader({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing = const [],
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: [
        IconTile(icon: icon, size: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.headlineSmall,
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodySmall,
              ),
            ],
          ),
        ),
        ...trailing,
        if (trailing.isEmpty)
          Icon(Icons.chevron_right_rounded, color: c.textSecondary),
      ],
    );
  }
}

/// Shows the demo/live state next to the signed-in role.
class LiveBadge extends StatelessWidget {
  const LiveBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final live = AppScope.of(context).isLive;
    return StatusBadge(
      label: tr(context, live ? 'liveBadge' : 'demoBadge'),
      tone: live ? BadgeTone.positive : BadgeTone.warning,
      dot: true,
    );
  }
}

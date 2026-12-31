import 'package:flutter/material.dart';

import '../api/models.dart';
import '../app_state.dart';
import '../i18n.dart';
import '../theme/app_theme.dart';
import '../widgets/ui.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _signOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr(context, 'signOutConfirm')),
        content: Text(tr(context, 'signedOut')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(tr(context, 'cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              tr(context, 'signOut'),
              style: TextStyle(
                color: context.colors.danger,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    AppScope.of(context).signOut();
    Navigator.of(context).pushNamedAndRemoveUntil('/login', (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final state = AppScope.of(context);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          Text(tr(context, 'settingsTitle'), style: context.text.headlineSmall),
          const SizedBox(height: 3),
          Text(tr(context, 'settingsSubtitle'), style: context.text.bodyMedium),
          const SizedBox(height: 18),
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(colors: [c.goldSoft, c.gold]),
                  ),
                  child: Center(
                    child: Text(
                      state.displayName.isEmpty
                          ? 'A'
                          : state.displayName[0].toUpperCase(),
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: c.onGold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(state.displayName, style: context.text.titleLarge),
                      const SizedBox(height: 2),
                      Text(
                        state.session == null
                            ? tr(context, 'memberSince')
                            : '${state.session!.username} · ${state.role.label}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall,
                      ),
                      const SizedBox(height: 4),
                      StatusBadge(
                        label: tr(
                          context,
                          state.isLive ? 'liveBadge' : 'demoBadge',
                        ),
                        tone: state.isLive
                            ? BadgeTone.positive
                            : BadgeTone.warning,
                        dot: true,
                      ),
                    ],
                  ),
                ),
                Icon(
                  Directionality.of(context) == TextDirection.rtl
                      ? Icons.chevron_left_rounded
                      : Icons.chevron_right_rounded,
                  color: c.textSecondary,
                ),
              ],
            ),
          ),
          if (state.isDemo) ...[
            const SizedBox(height: 18),
            SectionHeader(title: tr(context, 'switchRole')),
            const SizedBox(height: 8),
            AppCard(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  for (final role in const [
                    UserRole.customer,
                    UserRole.technician,
                    UserRole.serviceAdvisor,
                    UserRole.admin,
                  ])
                    InkWell(
                      key: Key('switch_role_${role.dbValue.toLowerCase()}'),
                      onTap: () => state.switchDemoRole(role),
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 9,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              state.role == role
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              size: 17,
                              color: state.role == role ? c.gold : c.textSecondary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                role.label,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: state.role == role
                                      ? c.gold
                                      : c.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 3),
            Text(tr(context, 'demoNoNetwork'), style: context.text.bodySmall),
          ],
          const SizedBox(height: 20),
          SectionHeader(title: tr(context, 'appearance')),
          const SizedBox(height: 8),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                IconTile(
                  icon: state.isDark
                      ? Icons.dark_mode_rounded
                      : Icons.light_mode_rounded,
                  size: 38,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state.isDark
                            ? tr(context, 'darkMode')
                            : tr(context, 'lightMode'),
                        style: context.text.titleMedium,
                      ),
                      Text(
                        tr(context, 'themeHint'),
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  value: state.isDark,
                  onChanged: (value) =>
                      state.setTheme(value ? ThemeMode.dark : ThemeMode.light),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SectionHeader(title: tr(context, 'languageLabel')),
          const SizedBox(height: 8),
          AppCard(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Expanded(
                  child: _LanguageTile(
                    label: 'English',
                    subtitle: 'LTR',
                    selected: !state.isArabic,
                    onTap: () => state.setArabic(false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _LanguageTile(
                    label: 'العربية',
                    subtitle: 'RTL',
                    selected: state.isArabic,
                    onTap: () => state.setArabic(true),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SectionHeader(title: tr(context, 'account')),
          const SizedBox(height: 8),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                _AccountRow(
                  icon: Icons.person_outline_rounded,
                  label: state.session == null
                      ? tr(context, 'profile')
                      : '${tr(context, 'roleLabel')}: ${state.role.label}',
                  trailing: StatusBadge(
                    label: state.connectionLabel,
                    tone: BadgeTone.neutral,
                  ),
                  onTap: () => showAppSnack(
                    context,
                    state.isLive
                        ? tr(context, 'liveBadge')
                        : tr(context, 'offlineMode'),
                    icon: Icons.dns_outlined,
                  ),
                ),
                Divider(color: c.border, height: 1),
                _AccountRow(
                  icon: Icons.sync_rounded,
                  label: tr(context, 'refresh'),
                  onTap: () async {
                    if (!state.isLive) {
                      showAppSnack(
                        context,
                        tr(context, 'offlineMode'),
                        icon: Icons.cloud_off_rounded,
                      );
                      return;
                    }
                    await state.refreshAll();
                    if (!context.mounted) return;
                    showAppSnack(
                      context,
                      tr(context, 'liveBadge'),
                      icon: Icons.check_circle_outline_rounded,
                    );
                  },
                ),
                Divider(color: c.border, height: 1),
                _AccountRow(
                  icon: Icons.notifications_none_rounded,
                  label: tr(context, 'notifications'),
                  trailing: StatusBadge(
                    label: tr(context, 'enabled'),
                    tone: BadgeTone.positive,
                  ),
                  onTap: () => showAppSnack(
                    context,
                    tr(context, 'comingSoon'),
                    icon: Icons.construction_rounded,
                  ),
                ),
                Divider(color: c.border, height: 1),
                _AccountRow(
                  icon: Icons.lock_outline_rounded,
                  label: tr(context, 'privacy'),
                  onTap: () => showAppSnack(
                    context,
                    tr(context, 'comingSoon'),
                    icon: Icons.construction_rounded,
                  ),
                ),
                Divider(color: c.border, height: 1),
                _AccountRow(
                  icon: Icons.help_outline_rounded,
                  label: tr(context, 'helpSupport'),
                  onTap: () => showAppSnack(
                    context,
                    tr(context, 'comingSoon'),
                    icon: Icons.construction_rounded,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            onTap: () => _signOut(context),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.logout_rounded, size: 17, color: c.danger),
                const SizedBox(width: 8),
                Text(
                  tr(context, 'signOut'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: c.danger,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text(
              'AutoCare v1.0.0',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: c.textSecondary.withValues(alpha: 0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LanguageTile extends StatelessWidget {
  const _LanguageTile({
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: selected ? c.gold.withValues(alpha: 0.10) : c.surfaceAlt,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: selected ? c.gold.withValues(alpha: 0.55) : c.border,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: selected ? c.gold : c.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: c.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_circle_rounded, size: 16, color: c.gold),
          ],
        ),
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 18, color: c.gold),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
            ),
            if (trailing != null)
              trailing!
            else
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
    );
  }
}

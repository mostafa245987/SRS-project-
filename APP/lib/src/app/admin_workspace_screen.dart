import '../styles/strings.dart';

import 'package:flutter/material.dart';

import '../components/workshop_metrics.dart';
import '../storage/admin_section.dart';
import '../storage/auth_repository.dart';
import '../storage/service_order_repository.dart';
import '../styles/app_theme.dart';
import '../styles/appearance_scope.dart';
import '../styles/customer_home_appearance.dart';
import '../utils/app_enums.dart';
import 'admin_directory.dart';

/// Checkpoint 2 Admin Workspace (SRS FR-16, FR-17, FR-18).
/// Displays live job counts by status, overdue active orders (UTC),
/// low-stock spare parts, and rule-based maintenance reminder evaluation.
class AdminWorkspaceScreen extends StatefulWidget {
  const AdminWorkspaceScreen({
    super.key,
    required this.session,
    required this.sessionGeneration,
    required this.repository,
    required this.onSignOut,
    this.isSessionActive,
  });

  final AuthSession session;
  final int sessionGeneration;
  final ServiceOrderRepository repository;
  final VoidCallback onSignOut;
  final bool Function(int generation, int userId)? isSessionActive;

  @override
  State<AdminWorkspaceScreen> createState() => _AdminWorkspaceScreenState();
}

class _AdminWorkspaceScreenState extends State<AdminWorkspaceScreen> {
  bool _loading = true;
  bool _evaluating = false;
  String? _error;
  String? _banner;
  Map<String, dynamic>? _overview;

  AdminSection? _section;
  int _epoch = 0;

  @override
  void didUpdateWidget(covariant AdminWorkspaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.sessionGeneration != oldWidget.sessionGeneration ||
        widget.session.userId != oldWidget.session.userId ||
        widget.session.token != oldWidget.session.token ||
        widget.session.role != oldWidget.session.role) {
      _epoch++;
      _section = null;
      _overview = null;
      _banner = _error = null;
      _evaluating = false;
      _load();
    }
  }

  bool _stillValid() {
    if (!mounted || widget.session.role != UserRole.admin) return false;
    final fn = widget.isSessionActive;
    return fn == null || fn(widget.sessionGeneration, widget.session.userId);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final epoch = _epoch;
    if (!_stillValid()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.repository.fetchAdminOverview(
        token: widget.session.token,
      );
      if (epoch != _epoch || !_stillValid()) return;
      setState(() {
        _overview = data;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (epoch != _epoch || !_stillValid()) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (epoch != _epoch || !_stillValid()) return;
      setState(() {
        _error = 'Unable to load admin overview.';
        _loading = false;
      });
    }
  }

  Future<void> _evaluateReminders() async {
    final epoch = _epoch;
    if (_evaluating || !_stillValid()) return;
    setState(() {
      _evaluating = true;
      _error = null;
      _banner = null;
    });
    try {
      final res = await widget.repository.evaluateMaintenanceReminders(
        token: widget.session.token,
      );
      if (epoch != _epoch || !_stillValid()) return;
      setState(() {
        _banner =
            'Evaluated ${res['evaluatedCount']} rules — ${res['dueCount']} due reminders flagged.';
        _evaluating = false;
      });
    } on ApiException catch (e) {
      if (epoch != _epoch || !_stillValid()) return;
      setState(() {
        _error = e.message;
        _evaluating = false;
      });
    } catch (_) {
      if (epoch != _epoch || !_stillValid()) return;
      setState(() {
        _error = 'Unable to evaluate maintenance reminders.';
        _evaluating = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_stillValid()) {
      return Scaffold(
        body: Center(child: Text(context.tr('Admin access required.'))),
      );
    }
    final section = _section;
    final epoch = _epoch;
    if (section != null) {
      return AdminDirectory(
        key: ValueKey((epoch, section)),
        section: section,
        repository: widget.repository,
        token: widget.session.token,
        userId: widget.session.userId,
        isCurrent: () => epoch == _epoch && _stillValid(),
        onClose: () {
          if (epoch == _epoch && _stillValid()) {
            setState(() => _section = null);
            _load();
          }
        },
      );
    }
    final theme = Theme.of(context);
    final counts = ((_overview?['statusCounts'] as Map<String, dynamic>?) ?? {})
        .map(
          (key, value) =>
              MapEntry(key.toString(), int.tryParse(value.toString()) ?? 0),
        );
    final overdue = (_overview?['overdueOrders'] as List<dynamic>?) ?? const [];
    final lowStock =
        (_overview?['lowStockParts'] as List<dynamic>?) ?? const [];

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: MediaQuery.textScalerOf(context).scale(16) > 21
            ? 88
            : 56,
        title: MediaQuery.textScalerOf(context).scale(16) > 21
            ? Text(
                context.tr('Admin'),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              )
            : Text(context.tr('AutoCare Admin')),
        actions: [
          const AppearanceButton(),
          IconButton(
            tooltip: context.tr('Refresh'),
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            onPressed: widget.onSignOut,
            tooltip: context.tr('Sign Out'),
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: _loading
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: Text(context.tr('Loading overview…'))),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_overview != null) ...[
                      WorkshopMetrics(
                        counts: counts,
                        overdue: overdue.length,
                        lowStock: lowStock.length,
                      ),
                      const SizedBox(height: 12),
                    ],
                    _sectionCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            context.tr('Management'),
                            style: theme.textTheme.titleMedium,
                          ),
                          for (final item in AdminSection.values) ...[
                            const Divider(height: 1),
                            TextButton(
                              key: Key('admin_open_${item.path}'),
                              onPressed: () => setState(() => _section = item),
                              child: Row(
                                children: [
                                  Icon(switch (item) {
                                    AdminSection.employees =>
                                      Icons.badge_outlined,
                                    AdminSection.services =>
                                      Icons.home_repair_service_outlined,
                                    AdminSection.parts =>
                                      Icons.inventory_2_outlined,
                                  }, size: 20),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text(context.tr(item.title))),
                                  Icon(
                                    context.arabic
                                        ? Icons.chevron_left
                                        : Icons.chevron_right,
                                    size: 18,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_banner != null) ...[
                      Container(
                        key: const Key('admin_reminder_banner'),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: CustomerHomeAppearance.of(context).emeraldBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: CustomerHomeAppearance.of(context)
                                .emeraldBorder,
                          ),
                        ),
                        child: Text(
                          context.tr(_banner!),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: CustomerHomeAppearance.of(context).emeraldFg,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_error != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: CustomerHomeAppearance.of(context)
                              .errorSurface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: CustomerHomeAppearance.of(context)
                                .cancelledBorder,
                          ),
                        ),
                        child: Text(
                          context.errorText(_error!),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: CustomerHomeAppearance.of(context).error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_overview != null) ...[
                      _sectionCard(
                        key: const Key('admin_status_counts_card'),
                        child: JobDistribution(counts: counts),
                      ),
                      const SizedBox(height: 12),
                      _sectionCard(
                        key: const Key('admin_overdue_card'),
                        accent: overdue.isEmpty
                            ? null
                            : AppTheme.statusDotCancelled,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.tr('Overdue Jobs (${overdue.length})'),
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            if (overdue.isEmpty)
                              Text(
                                context.tr(
                                  'No active jobs are past their estimated pickup time.',
                                ),
                                style: theme.textTheme.bodySmall,
                              )
                            else
                              for (final o in overdue)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Text(
                                    context.tr(
                                      '• ${context.id(o['orderNumber'] as String)} (${JobStatus.values.where((s) => s.dbValue == o['status']).firstOrNull?.label ?? o['status']}) — ${o['customerName']} • ${context.id(o['plateNumber'] as String)}',
                                    ),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: CustomerHomeAppearance.of(context)
                                          .error,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      _sectionCard(
                        key: const Key('admin_low_stock_card'),
                        accent: lowStock.isEmpty
                            ? null
                            : AppTheme.priorityAmberStrip,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.tr(
                                'Inventory Alerts (${lowStock.length})',
                              ),
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            if (lowStock.isEmpty)
                              Text(
                                context.tr(
                                  'All active spare parts are above their reorder threshold.',
                                ),
                                style: theme.textTheme.bodySmall,
                              )
                            else
                              for (final p in lowStock)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Text(
                                    context.tr(
                                      '• ${p['name']} (${p['partNumber']}): stock ${p['quantityInStock']} / reorder ${p['reorderLevel']}',
                                    ),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: CustomerHomeAppearance.of(context)
                                          .amberFg,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    FilledButton.icon(
                      key: const Key('admin_evaluate_reminders_button'),
                      onPressed: _evaluating ? null : _evaluateReminders,
                      style: FilledButton.styleFrom(
                        backgroundColor: CustomerHomeAppearance.of(context)
                            .actionFill,
                        foregroundColor: CustomerHomeAppearance.of(context)
                            .onAction,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: const Icon(
                        Icons.notifications_active_outlined,
                        size: 18,
                      ),
                      label: Text(
                        context.tr(
                          _evaluating
                              ? 'Evaluating...'
                              : 'Evaluate Maintenance Reminders',
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _sectionCard({Key? key, Color? accent, required Widget child}) {
    return Container(
      key: key,
      decoration: CustomerHomeAppearance.of(context).panel,
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(width: double.infinity, child: child),
          ),
          if (accent != null)
            PositionedDirectional(
              start: 0,
              top: 0,
              bottom: 0,
              width: 4,
              child: ColoredBox(color: accent),
            ),
        ],
      ),
    );
  }
}

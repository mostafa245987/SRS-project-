import '../styles/strings.dart';

import 'package:flutter/material.dart';

import '../components/refresh_surface.dart';
import '../components/session_feedback.dart';
import '../components/status_badge.dart';
import '../storage/auth_repository.dart';
import '../storage/service_order_repository.dart';
import '../styles/appearance_scope.dart';
import '../styles/customer_home_appearance.dart';
import '../utils/app_enums.dart';
import 'technician_order_work_screen.dart';

/// Phase 1 + 2C Technician view: displays only orders actively assigned
/// to the signed-in technician, shows approval readiness on PENDING orders
/// (without exposing financial pricing details), and gates `PENDING -> IN_SERVICE`.
class TechnicianOrdersScreen extends StatefulWidget {
  const TechnicianOrdersScreen({
    super.key,
    required this.session,
    required this.repository,
    required this.onSignOut,
    this.sessionGeneration = 0,
    this.isSessionActive,
  });

  final AuthSession session;
  final ServiceOrderRepository repository;
  final VoidCallback onSignOut;
  final int sessionGeneration;
  final bool Function(int generation, int userId)? isSessionActive;

  @override
  State<TechnicianOrdersScreen> createState() => _TechnicianOrdersScreenState();
}

class _TechnicianOrdersScreenState extends State<TechnicianOrdersScreen> {
  SessionFeedback _feedback = SessionFeedback();
  bool _loading = true;
  bool _hasData = false;
  bool get _writing => _updatingOrderId != null;
  bool get _locked => _loading || _writing || _error != null;
  String? _error;
  List<TechnicianOrderSummary> _orders = const [];
  int? _updatingOrderId;

  bool _stillValidSession() {
    if (!mounted) return false;
    final check = widget.isSessionActive;
    if (check == null) return true;
    return check(widget.sessionGeneration, widget.session.userId);
  }

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  int _epoch = 0;
  @override
  void didUpdateWidget(covariant TechnicianOrdersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sessionGeneration != widget.sessionGeneration ||
        oldWidget.session.userId != widget.session.userId ||
        oldWidget.session.token != widget.session.token) {
      _epoch++;
      _feedback = SessionFeedback();
      _orders = const [];
      _hasData = false;
      _updatingOrderId = null;
      _loadOrders();
    }
  }

  Future<void> _loadOrders() async {
    final epoch = _epoch;
    if (!_stillValidSession()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final orders = await widget.repository.fetchTechnicianOrders(
        token: widget.session.token,
      );
      if (epoch != _epoch || !_stillValidSession()) return;
      setState(() {
        _orders = orders;
        _hasData = true;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (epoch != _epoch || !_stillValidSession()) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (epoch != _epoch || !_stillValidSession()) return;
      setState(() {
        _error = 'Unable to load assigned orders.';
        _loading = false;
      });
    }
  }

  Future<void> _startOrder(TechnicianOrderSummary order) async {
    final epoch = _epoch;
    if (_locked || !_stillValidSession()) return;
    setState(() {
      _updatingOrderId = order.serviceOrderId;
    });
    try {
      final updated = await widget.repository.startServiceOrder(
        token: widget.session.token,
        serviceOrderId: order.serviceOrderId,
      );
      if (!mounted || epoch != _epoch || !_stillValidSession()) return;
      setState(() {
        _orders = _orders
            .map(
              (o) => o.serviceOrderId == updated.serviceOrderId ? updated : o,
            )
            .toList();
      });
      _feedback.success(
        SnackBar(
          content: Text(
            context.tr(
              '${context.id(updated.orderNumber)} started (In Service).',
            ),
          ),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted || epoch != _epoch || !_stillValidSession()) return;
      _feedback.error(
        SnackBar(
          content: Text(context.errorText(e.message)),
          backgroundColor: CustomerHomeAppearance.of(context).errorFill,
        ),
      );
      if (e.isEstimateNotApproved ||
          e.statusCode == 409 ||
          e.statusCode == 403) {
        await _loadOrders();
      }
    } catch (_) {
      if (!mounted || epoch != _epoch || !_stillValidSession()) return;
      _feedback.error(
        SnackBar(
          content: Text(context.tr('Unable to start service order.')),
          backgroundColor: CustomerHomeAppearance.of(context).errorFill,
        ),
      );
    } finally {
      if (epoch == _epoch && _stillValidSession()) {
        setState(() {
          _updatingOrderId = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final compactTitle =
        MediaQuery.sizeOf(context).width < 375 ||
        MediaQuery.textScalerOf(context).scale(14) > 18;
    return ScaffoldMessenger(
      key: _feedback.key,
      child: Scaffold(
        appBar: AppBar(
          title: compactTitle ? null : Text(context.tr('Assigned Orders')),
          bottom: compactTitle
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(52),
                  child: Container(
                    height: 52,
                    alignment: AlignmentDirectional.centerStart,
                    padding: const EdgeInsetsDirectional.only(
                      start: 16,
                      end: 16,
                    ),
                    child: Text(
                      context.tr('Assigned Orders'),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                )
              : null,
          actions: [
            const AppearanceButton(),
            IconButton(
              key: const Key('tech_refresh_button'),
              tooltip: context.tr('Refresh'),
              onPressed: _loading || _writing ? null : _loadOrders,
              icon: const Icon(Icons.refresh_rounded),
            ),
            IconButton(
              key: const Key('tech_sign_out_button'),
              onPressed: widget.onSignOut,
              tooltip: context.tr('Sign Out'),
              icon: const Icon(Icons.logout_rounded),
            ),
          ],
        ),
        body: RefreshSurface(
          refreshing: _hasData && _loading,
          error: _hasData ? _error : null,
          onRetry: () => _loadOrders(),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  context.tr(
                    'Signed in as ${widget.session.fullName} (${widget.session.username})',
                  ),
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                if (_loading && !_hasData)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: CustomerHomeAppearance.of(context).accent,
                      ),
                    ),
                  )
                else if (!_hasData && _error != null)
                  Container(
                    decoration: BoxDecoration(
                      color: CustomerHomeAppearance.of(context).surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: CustomerHomeAppearance.of(context).border,
                      ),
                      boxShadow: CustomerHomeAppearance.of(context).cardShadows,
                    ),
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr('Could not load orders'),
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          context.errorText(_error!),
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 14),
                        FilledButton(
                          onPressed: _loadOrders,
                          child: Text(context.tr('Try Again')),
                        ),
                      ],
                    ),
                  )
                else if (_orders.isEmpty)
                  Container(
                    key: const Key('tech_empty_orders_card'),
                    decoration: BoxDecoration(
                      color: CustomerHomeAppearance.of(context).surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: CustomerHomeAppearance.of(context).border,
                      ),
                      boxShadow: CustomerHomeAppearance.of(context).cardShadows,
                    ),
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.assignment_turned_in_outlined,
                          color: CustomerHomeAppearance.of(context).accent,
                          size: 28,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          context.tr('No assigned service orders'),
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          context.tr(
                            'Only orders currently assigned to your account appear here.',
                          ),
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  )
                else
                  ..._orders.map((order) {
                    final isUpdating = _updatingOrderId == order.serviceOrderId;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Container(
                        key: Key('tech_order_card_${order.serviceOrderId}'),
                        decoration: BoxDecoration(
                          color: CustomerHomeAppearance.of(context).surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: order.canStartService
                                ? CustomerHomeAppearance.of(context).ring
                                : CustomerHomeAppearance.of(context).border,
                          ),
                          boxShadow: CustomerHomeAppearance.of(context)
                              .cardShadows,
                        ),
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 10,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                StatusBadge(status: order.status),
                                Text(
                                  context.id(order.orderNumber),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              context.tr(
                                compactTitle
                                    ? '${order.vehicleName}\n${context.id(order.plateNumber)}'
                                    : '${order.vehicleName} • ${context.id(order.plateNumber)}',
                              ),
                              style: theme.textTheme.titleMedium,
                            ),
                            if (order.reportedProblem.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                order.reportedProblem,
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                            if (order.status == JobStatus.inService ||
                                order.status == JobStatus.waitingForParts ||
                                order.status == JobStatus.completed) ...[
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                key: Key(
                                  'tech_open_work_${order.serviceOrderId}',
                                ),
                                onPressed: _locked
                                    ? null
                                    : () {
                                        Navigator.of(context)
                                            .push<void>(
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    TechnicianOrderWorkScreen(
                                                      serviceOrderId:
                                                          order.serviceOrderId,
                                                      orderNumber:
                                                          order.orderNumber,
                                                      session: widget.session,
                                                      sessionGeneration: widget
                                                          .sessionGeneration,
                                                      repository:
                                                          widget.repository,
                                                      isSessionActive: widget
                                                          .isSessionActive,
                                                    ),
                                              ),
                                            )
                                            .then((_) {
                                              if (_stillValidSession()) {
                                                _loadOrders();
                                              }
                                            });
                                      },
                                icon: const Icon(
                                  Icons.fact_check_outlined,
                                  size: 18,
                                ),
                                label: Text(
                                  context.tr(
                                    order.status == JobStatus.completed
                                        ? 'View Work Summary'
                                        : 'Open Work & Checklist',
                                  ),
                                ),
                              ),
                            ],
                            if (order.status == JobStatus.pending) ...[
                              const SizedBox(height: 10),
                              Container(
                                key: Key(
                                  'tech_approval_status_${order.serviceOrderId}',
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: order.estimateApproved
                                      ? CustomerHomeAppearance.of(context)
                                            .emeraldBg
                                      : CustomerHomeAppearance.of(context)
                                            .warningSurface,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  context.tr(
                                    order.estimateApproved
                                        ? 'Estimate Approved — Ready to Start'
                                        : 'Awaiting Customer Approval',
                                  ),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: order.estimateApproved
                                        ? CustomerHomeAppearance.of(context)
                                              .emeraldFg
                                        : CustomerHomeAppearance.of(context)
                                              .warning,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              if (order.canStartService)
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: CustomerHomeAppearance.of(context)
                                        .ctaGradient,
                                    borderRadius: BorderRadius.circular(14),
                                    boxShadow: CustomerHomeAppearance.of(
                                      context,
                                    ).ctaShadows,
                                  ),
                                  child: FilledButton(
                                    key: Key(
                                      'tech_start_order_${order.serviceOrderId}',
                                    ),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: Colors.transparent,
                                      shadowColor: Colors.transparent,
                                      surfaceTintColor: Colors.transparent,
                                    ),
                                    onPressed: _locked
                                        ? null
                                        : () => _startOrder(order),
                                    child: isUpdating
                                        ? SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.2,
                                              color: CustomerHomeAppearance.of(
                                                context,
                                              ).onAction,
                                            ),
                                          )
                                        : Text(context.tr('Start Service')),
                                  ),
                                )
                              else
                                FilledButton(
                                  key: Key(
                                    'tech_start_blocked_${order.serviceOrderId}',
                                  ),
                                  onPressed: null,
                                  child: Text(
                                    context.tr(
                                      'Start Service (Approval Required)',
                                    ),
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

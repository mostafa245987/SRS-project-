import '../styles/strings.dart';

import 'package:flutter/material.dart';

import '../components/refresh_surface.dart';
import '../components/status_badge.dart';
import '../storage/auth_repository.dart';
import '../storage/service_order_repository.dart';
import '../styles/customer_home_appearance.dart';
import '../utils/app_enums.dart';

/// Phase 3B Advisor Parts Management Screen (FR-10 / FR-11).
/// - Restocks spare parts (`PURCHASE` movement; zero `USAGE` movements).
/// - Marks `UNAVAILABLE`/`REQUESTED` part requests `AVAILABLE` when live stock covers demand.
/// - Allows pre-issue cancel or resuming `WAITING_FOR_PARTS -> IN_SERVICE`.
class AdvisorPartsScreen extends StatefulWidget {
  const AdvisorPartsScreen({
    super.key,
    required this.serviceOrderId,
    required this.orderNumber,
    required this.session,
    required this.sessionGeneration,
    required this.repository,
    this.isSessionActive,
  });

  final int serviceOrderId;
  final String orderNumber;
  final AuthSession session;
  final int sessionGeneration;
  final ServiceOrderRepository repository;
  final bool Function(int generation, int userId)? isSessionActive;

  @override
  State<AdvisorPartsScreen> createState() => _AdvisorPartsScreenState();
}

class _AdvisorPartsScreenState extends State<AdvisorPartsScreen> {
  bool _loading = true;
  bool _hasData = false;
  bool get _writing => _busy;
  bool get _locked => _loading || _writing || _loadError != null;
  bool _busy = false;
  String? _loadError;
  String? _bannerMessage;
  bool _bannerIsError = false;
  JobStatus _orderStatus = JobStatus.inService;
  List<OrderPartUsage> _parts = const [];

  bool _stillValidSession() {
    if (!mounted) return false;
    final check = widget.isSessionActive;
    if (check == null) return true;
    return check(widget.sessionGeneration, widget.session.userId);
  }

  @override
  void initState() {
    super.initState();
    _loadParts();
  }

  Future<void> _loadParts({bool keepBanner = false}) async {
    if (!_stillValidSession()) return;
    setState(() {
      _loading = true;
      _loadError = null;
      if (!keepBanner) _bannerMessage = null;
    });
    try {
      final res = await widget.repository.fetchOrderParts(
        token: widget.session.token,
        serviceOrderId: widget.serviceOrderId,
      );
      if (!_stillValidSession()) return;
      setState(() {
        _orderStatus = res.orderStatus;
        _parts = res.parts;
        _hasData = true;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!_stillValidSession()) return;
      setState(() {
        _loadError = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!_stillValidSession()) return;
      setState(() {
        _loadError = 'Unable to load order parts.';
        _loading = false;
      });
    }
  }

  Future<void> _restock(OrderPartUsage pu, int qty) async {
    if (_locked || !_stillValidSession()) return;
    setState(() {
      _busy = true;
      _bannerMessage = null;
    });
    try {
      final updated = await widget.repository.restockPart(
        token: widget.session.token,
        partId: pu.partId,
        quantity: qty,
      );
      if (!_stillValidSession()) return;
      setState(() {
        _busy = false;
        _bannerMessage =
            'Restocked ${updated.name} (+$qty). Current stock: ${updated.quantityInStock}.';
        _bannerIsError = false;
      });
      await _loadParts(keepBanner: true);
    } on ApiException catch (e) {
      if (!_stillValidSession()) return;
      setState(() {
        _busy = false;
        _bannerMessage = e.message;
        _bannerIsError = true;
      });
    } catch (_) {
      if (!_stillValidSession()) return;
      setState(() {
        _busy = false;
        _bannerMessage = 'Unable to restock part.';
        _bannerIsError = true;
      });
    }
  }

  Future<void> _markAvailable(OrderPartUsage pu) async {
    if (_locked || !_stillValidSession()) return;
    setState(() {
      _busy = true;
      _bannerMessage = null;
    });
    try {
      await widget.repository.markPartAvailable(
        token: widget.session.token,
        serviceOrderId: widget.serviceOrderId,
        partUsageId: pu.partUsageId,
      );
      if (!_stillValidSession()) return;
      setState(() {
        _busy = false;
        _bannerMessage = '${pu.partName} marked Available.';
        _bannerIsError = false;
      });
      await _loadParts(keepBanner: true);
    } on ApiException catch (e) {
      if (!_stillValidSession()) return;
      setState(() {
        _busy = false;
        _bannerMessage = e.message;
        _bannerIsError = true;
      });
    } catch (_) {
      if (!_stillValidSession()) return;
      setState(() {
        _busy = false;
        _bannerMessage = 'Unable to mark part available.';
        _bannerIsError = true;
      });
    }
  }

  Future<void> _resumeOrder() async {
    if (_locked || !_stillValidSession()) return;
    setState(() {
      _busy = true;
      _bannerMessage = null;
    });
    try {
      final next = await widget.repository.resumeServiceOrder(
        token: widget.session.token,
        serviceOrderId: widget.serviceOrderId,
      );
      if (!_stillValidSession()) return;
      setState(() {
        _busy = false;
        _orderStatus = next;
        _bannerMessage = 'Order resumed (In Service).';
        _bannerIsError = false;
      });
      await _loadParts(keepBanner: true);
    } on ApiException catch (e) {
      if (!_stillValidSession()) return;
      setState(() {
        _busy = false;
        _bannerMessage = e.message;
        _bannerIsError = true;
      });
    } catch (_) {
      if (!_stillValidSession()) return;
      setState(() {
        _busy = false;
        _bannerMessage = 'Unable to resume service order.';
        _bannerIsError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canResume =
        _orderStatus == JobStatus.waitingForParts &&
        !_parts.any(
          (p) => p.status == 'UNAVAILABLE' || p.status == 'REQUESTED',
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Parts • ${context.id(widget.orderNumber)}')),
        actions: [
          IconButton(
            key: const Key('advisor_parts_refresh'),
            onPressed: _loading || _writing ? null : () => _loadParts(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshSurface(
        refreshing: _hasData && _loading,
        error: _hasData ? _loadError : null,
        onRetry: () => _loadParts(),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          child: _loading && !_hasData
              ? Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(
                    child: CircularProgressIndicator(
                      color: CustomerHomeAppearance.of(context).accent,
                    ),
                  ),
                )
              : !_hasData && _loadError != null
              ? Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.errorText(_loadError!),
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () => _loadParts(),
                          child: Text(context.tr('Try Again')),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      runSpacing: 4,
                      children: [
                        StatusBadge(status: _orderStatus),
                        const SizedBox(width: 10),
                        Text(
                          context.id(widget.orderNumber),
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: CustomerHomeAppearance.of(context).accent,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    if (_bannerMessage != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        key: const Key('advisor_parts_banner'),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _bannerIsError
                              ? CustomerHomeAppearance.of(context).errorSurface
                              : CustomerHomeAppearance.of(context).electricBlue
                                    .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          context.tr(_bannerMessage!),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: _bannerIsError
                                ? CustomerHomeAppearance.of(context).error
                                : CustomerHomeAppearance.of(context).accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    if (_parts.isEmpty)
                      Text(
                        context.tr('No spare part requests on this order.'),
                        style: theme.textTheme.bodySmall,
                      )
                    else
                      ..._parts.map(
                        (pu) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Container(
                            key: Key('advisor_part_card_${pu.partUsageId}'),
                            decoration: BoxDecoration(
                              color: CustomerHomeAppearance.of(context).surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: CustomerHomeAppearance.of(context)
                                    .border,
                              ),
                              boxShadow: CustomerHomeAppearance.of(context)
                                  .cardShadows,
                            ),
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.tr(
                                    '${pu.partName} (${pu.partNumber})',
                                  ),
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: CustomerHomeAppearance.of(context)
                                        .accent,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  context.tr(
                                    'Status: ${pu.status} • Qty ${pu.quantityRequested} (Used ${pu.quantityUsed}) • Stock: ${pu.currentStock}',
                                  ),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                if (pu.status == 'UNAVAILABLE' ||
                                    pu.status == 'REQUESTED') ...[
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      OutlinedButton.icon(
                                        key: Key(
                                          'advisor_restock_${pu.partUsageId}',
                                        ),
                                        onPressed: _locked
                                            ? null
                                            : () => _restock(
                                                pu,
                                                pu.quantityRequested,
                                              ),
                                        icon: const Icon(
                                          Icons.inventory_2_outlined,
                                          size: 16,
                                        ),
                                        label: Text(
                                          context.tr(
                                            'Restock +${pu.quantityRequested}',
                                          ),
                                        ),
                                      ),
                                      FilledButton.tonal(
                                        key: Key(
                                          'advisor_mark_avail_${pu.partUsageId}',
                                        ),
                                        onPressed:
                                            _locked ||
                                                pu.currentStock <
                                                    pu.quantityRequested
                                            ? null
                                            : () => _markAvailable(pu),
                                        child: Text(
                                          context.tr('Mark Available'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (canResume) ...[
                      const SizedBox(height: 8),
                      FilledButton(
                        key: const Key('advisor_resume_order_button'),
                        onPressed: _locked ? null : _resumeOrder,
                        child: Text(context.tr('Resume Service')),
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

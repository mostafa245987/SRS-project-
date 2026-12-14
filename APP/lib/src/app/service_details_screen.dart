import '../styles/strings.dart';

import 'package:flutter/material.dart';

import '../components/change_feedback.dart';
import '../components/status_badge.dart';
import '../storage/auth_repository.dart';
import '../storage/service_order_repository.dart';
import '../styles/app_theme.dart';
import '../styles/customer_home_appearance.dart';
import '../utils/app_enums.dart';

/// Live Customer Service Details & Itemized Price Estimate Review (FR-06, FR-07).
/// - Clearly separates Pickup ETA from Itemized Price Estimate.
/// - Read-only for non-PENDING statuses (Approve/Decline hidden).
/// - Handles `409 STALE_ESTIMATE` cleanly by reloading without auto-submitting.
/// - Discards both stale data AND stale errors if sessionGeneration changes
///   while an async request is in flight.
class ServiceDetailsScreen extends StatefulWidget {
  const ServiceDetailsScreen({
    super.key,
    required this.serviceOrderId,
    required this.session,
    required this.sessionGeneration,
    required this.repository,
    this.isSessionActive,
    this.nowUtcProvider,
  });

  final int serviceOrderId;
  final AuthSession session;
  final int sessionGeneration;
  final ServiceOrderRepository repository;
  final bool Function(int generation, int userId)? isSessionActive;
  final DateTime Function()? nowUtcProvider;

  @override
  State<ServiceDetailsScreen> createState() => _ServiceDetailsScreenState();
}

class _ServiceDetailsScreenState extends State<ServiceDetailsScreen> {
  bool _loading = true;
  bool _submittingDecision = false;
  String? _error;
  String? _staleNotice;
  ServiceOrderDetails? _details;
  ServiceInvoiceDetails? _invoice;

  bool _stillValidSession() {
    if (!mounted) return false;
    final check = widget.isSessionActive;
    if (check == null) return true;
    return check(widget.sessionGeneration, widget.session.userId);
  }

  DateTime? get _nowUtc => widget.nowUtcProvider?.call();

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  Future<void> _loadDetails({bool preserveStaleNotice = false}) async {
    if (!_stillValidSession()) return;
    setState(() {
      _loading = true;
      _error = null;
      if (!preserveStaleNotice) {
        _staleNotice = null;
      }
    });

    try {
      final fetched = await widget.repository.fetchServiceOrderDetails(
        token: widget.session.token,
        serviceOrderId: widget.serviceOrderId,
        nowUtc: _nowUtc,
      );
      if (!_stillValidSession()) return;

      ServiceInvoiceDetails? fetchedInvoice;
      if (fetched.status == JobStatus.completed ||
          fetched.status == JobStatus.delivered) {
        try {
          fetchedInvoice = await widget.repository.fetchInvoice(
            token: widget.session.token,
            serviceOrderId: widget.serviceOrderId,
            allowNotFound: true,
            nowUtc: _nowUtc,
          );
        } catch (_) {
          // Keep service details visible even if invoice endpoint is unavailable
          fetchedInvoice = null;
        }
      }
      if (!_stillValidSession()) return;
      setState(() {
        _details = fetched;
        _invoice = fetchedInvoice;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!_stillValidSession()) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!_stillValidSession()) return;
      setState(() {
        _error = 'Unable to load service details.';
        _loading = false;
      });
    }
  }

  Future<void> _submitDecision(String decision) async {
    final est = _details?.estimate;
    if (est == null || _loading || _submittingDecision) return;

    setState(() {
      _submittingDecision = true;
      _staleNotice = null;
    });

    try {
      final updatedEstimate = await widget.repository.submitEstimateDecision(
        token: widget.session.token,
        serviceOrderId: widget.serviceOrderId,
        versionNumber: est.versionNumber,
        versionHash: est.versionHash,
        decision: decision,
        nowUtc: _nowUtc,
      );
      if (!_stillValidSession()) return;
      final current = _details;
      if (current != null) {
        setState(() {
          _details = ServiceOrderDetails(
            serviceOrderId: current.serviceOrderId,
            orderNumber: current.orderNumber,
            status: current.status,
            statusSummary: current.statusSummary,
            vehicle: current.vehicle,
            estimatedCompletionLabel: current.estimatedCompletionLabel,
            waitingReasonLabel: current.waitingReasonLabel,
            cancellationReason: current.cancellationReason,
            estimate: updatedEstimate,
          );
          _submittingDecision = false;
        });
      }
    } on ApiException catch (e) {
      if (!_stillValidSession()) return;
      if (e.isStaleEstimate) {
        setState(() {
          _submittingDecision = false;
          _staleNotice = 'The estimate was updated by your advisor. Showing the latest revision for your review.';
        });
        await _loadDetails(preserveStaleNotice: true);
        return;
      }
      setState(() {
        _submittingDecision = false;
        _staleNotice = e.message;
      });
    } catch (_) {
      if (!_stillValidSession()) return;
      setState(() {
        _submittingDecision = false;
        _staleNotice = 'Unable to submit your decision. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Service Details')),
        bottom: _loading && _details != null
            ? PreferredSize(
                preferredSize: Size.zero,
                child: ColoredBox(
                  color: CustomerHomeAppearance.of(context).electricBlue,
                  child: SizedBox(height: 3, width: double.infinity),
                ),
              )
            : null,
        actions: [
          IconButton(
            key: const Key('details_refresh_button'),
            tooltip: context.tr('Refresh'),
            onPressed: _loading || _submittingDecision
                ? null
                : () => _loadDetails(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          key: const Key('service_details_scroll_view'),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          child: _loading && _details == null
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Center(
                    child: Text(context.tr('Loading service details…')),
                  ),
                )
              : _error != null
              ? _DetailsErrorCard(
                  message: _error!,
                  onRetry: () => _loadDetails(),
                )
              : _details == null
              ? const SizedBox.shrink()
              : _buildDetailsBody(context, theme, _details!),
        ),
      ),
    );
  }

  Widget _buildDetailsBody(
    BuildContext context,
    ThemeData theme,
    ServiceOrderDetails details,
  ) {
    final estimate = details.estimate;
    final invoice = _invoice;
    final isFinished =
        details.status == JobStatus.completed ||
        details.status == JobStatus.delivered ||
        details.status == JobStatus.cancelled;
    final isApprovalNeeded =
        details.status == JobStatus.pending &&
        estimate != null &&
        estimate.currentDecision == null;
    final hasFinalInvoice =
        invoice != null &&
        (details.status == JobStatus.completed ||
            details.status == JobStatus.delivered);

    final summaryCard = _buildServiceSummaryCard(theme, details);
    final staleBanner = _staleNotice != null ? _buildStaleNotice(theme) : null;
    final invoiceCard = hasFinalInvoice
        ? _buildCustomerInvoiceCard(theme, invoice)
        : null;

    // Never show "No estimate prepared yet" on finished orders (COMPLETED/DELIVERED/CANCELLED).
    final Widget? estimateCard;
    if (estimate == null && isFinished) {
      estimateCard = null;
    } else {
      estimateCard = _buildEstimateCard(
        theme,
        details: details,
        estimate: estimate,
        isPriorityApproval: isApprovalNeeded,
        isQuietHistorical: hasFinalInvoice && estimate != null,
      );
    }

    // Priority ordering:
    // 1. Pending approval: Amber-accented published quote + Approve/Decline FIRST.
    // 2. Final invoice present: Service summary -> Navy/Emerald-accented Final Invoice -> Quiet historical quote.
    // 3. Otherwise: Service summary -> Estimate card (omitted if null on finished orders).
    final List<Widget> sections = [];
    if (isApprovalNeeded) {
      if (staleBanner != null) sections.add(staleBanner);
      if (estimateCard != null) sections.add(estimateCard);
      sections.add(summaryCard);
    } else {
      sections.add(summaryCard);
      if (staleBanner != null) sections.add(staleBanner);
      if (invoiceCard != null) sections.add(invoiceCard);
      if (estimateCard != null) sections.add(estimateCard);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < sections.length; i++) ...[
          if (i > 0) const SizedBox(height: 14),
          sections[i],
        ],
      ],
    );
  }

  (String label, String value) _resolveSummaryStatusBox(
    ServiceOrderDetails details,
  ) {
    switch (details.status) {
      case JobStatus.inService:
        return (
          'Estimated pickup',
          details.estimatedCompletionLabel ?? 'No pickup estimate yet',
        );
      case JobStatus.waitingForParts:
        return ('Service paused', 'Waiting for parts');
      case JobStatus.completed:
        return ('Service complete', 'Ready for pickup');
      case JobStatus.delivered:
        return ('Handover complete', 'Vehicle delivered');
      case JobStatus.cancelled:
        return ('Service status', 'Service cancelled');
      case JobStatus.pending:
        if (details.estimatedCompletionLabel != null) {
          return ('Estimated pickup', details.estimatedCompletionLabel!);
        }
        return ('Check-in complete', 'Queued for service');
    }
  }

  Widget _buildServiceSummaryCard(
    ThemeData theme,
    ServiceOrderDetails details,
  ) {
    final (boxLabel, boxValue) = _resolveSummaryStatusBox(details);

    return Container(
      key: const Key('details_service_summary_card'),
      decoration: BoxDecoration(
        color: CustomerHomeAppearance.of(context).surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CustomerHomeAppearance.of(context).border),
        boxShadow: CustomerHomeAppearance.of(context).cardShadows,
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
              ChangeFeedback(
                value: details.status,
                paused: details.status == JobStatus.waitingForParts,
                child: StatusBadge(status: details.status),
              ),
              Text(
                context.id(details.orderNumber),
                key: const Key('details_order_number'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: CustomerHomeAppearance.of(context).accent,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(details.vehicle.displayName, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            context.tr(
              '${context.id(details.vehicle.plateNumber)} • ${_formatKm(details.vehicle.currentOdometerKm)}',
            ),
            style: theme.textTheme.bodySmall?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: CustomerHomeAppearance.of(context).inset,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr(boxLabel), style: theme.textTheme.bodySmall),
                const SizedBox(height: 2),
                Text(
                  context.tr(boxValue),
                  key: const Key('details_pickup_eta'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: CustomerHomeAppearance.of(context).accent,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            context.tr(details.statusSummary),
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _buildStaleNotice(ThemeData theme) {
    return Container(
      key: const Key('details_stale_notice'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: CustomerHomeAppearance.of(context).amberBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: CustomerHomeAppearance.of(context).amberBorder,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: CustomerHomeAppearance.of(context).amberFg,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.errorText(_staleNotice!),
              style: theme.textTheme.bodySmall?.copyWith(
                color: CustomerHomeAppearance.of(context).amberFg,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEstimateCard(
    ThemeData theme, {
    required ServiceOrderDetails details,
    required ServiceOrderEstimate? estimate,
    required bool isPriorityApproval,
    required bool isQuietHistorical,
  }) {
    final canDecide = isPriorityApproval;

    return Container(
      key: const Key('details_estimate_card'),
      decoration: BoxDecoration(
        color: CustomerHomeAppearance.of(context).surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isPriorityApproval
              ? CustomerHomeAppearance.of(context).amberBorder
              : CustomerHomeAppearance.of(context).border,
        ),
        boxShadow: isQuietHistorical
            ? const []
            : CustomerHomeAppearance.of(context).cardShadows,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isPriorityApproval)
            Container(
              key: const Key('estimate_priority_amber_strip'),
              height: 3,
              color: AppTheme.priorityAmberStrip,
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: estimate == null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('Price Estimate'),
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        context.tr('No estimate prepared yet'),
                        key: const Key('details_no_estimate_text'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: CustomerHomeAppearance.of(context).accent,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        context.tr(
                          'Your service advisor will publish an itemized price estimate once inspection is complete.',
                        ),
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ChangeFeedback(
                        value: (
                          estimate.revisionId,
                          estimate.versionNumber,
                          estimate.totalCents,
                          estimate.currentDecision?.decision,
                        ),
                        paused: details.status == JobStatus.waitingForParts,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              context.tr(
                                isQuietHistorical
                                    ? 'Historical Quote (v${estimate.versionNumber})'
                                    : 'Price Estimate (v${estimate.versionNumber})',
                              ),
                              key: const Key('details_estimate_version'),
                              style:
                                  (isQuietHistorical
                                          ? theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  color:
                                                      CustomerHomeAppearance.of(
                                                        context,
                                                      ).muted,
                                                  fontWeight: FontWeight.w600,
                                                )
                                          : theme.textTheme.titleMedium)
                                      ?.copyWith(
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                            ),
                            _DecisionPill(
                              decision: estimate.currentDecision,
                              isQuiet: isQuietHistorical,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      ...estimate.items.map(
                        (item) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 12,
                            runSpacing: 4,
                            children: [
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    context.tr(item.description),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    context.tr(
                                      "${item.lineType == 'SERVICE' ? 'Service' : 'Part'} • Qty ${item.quantity} × ${ServiceOrderRepository.formatCurrency(item.unitPrice, estimate.currency)}",
                                    ),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontFeatures: AppTheme.figures,
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                context.tr(
                                  ServiceOrderRepository.formatCurrency(
                                    item.lineTotal,
                                    estimate.currency,
                                  ),
                                ),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: AppTheme.figures,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Divider(height: 20),
                      _TotalRow(
                        label: 'Services subtotal',
                        value: ServiceOrderRepository.formatCurrency(
                          estimate.servicesSubtotal,
                          estimate.currency,
                        ),
                      ),
                      const SizedBox(height: 4),
                      _TotalRow(
                        label: 'Parts subtotal',
                        value: ServiceOrderRepository.formatCurrency(
                          estimate.partsSubtotal,
                          estimate.currency,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _TotalRow(
                        label: 'Estimated Total',
                        value: ServiceOrderRepository.formatCurrency(
                          estimate.total,
                          estimate.currency,
                        ),
                        emphasize: true,
                        valueKey: const Key('details_estimate_total'),
                      ),
                      if (estimate.customerNotes != null &&
                          estimate.customerNotes!.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: CustomerHomeAppearance.of(context).inset,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            estimate.customerNotes!,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                      if (canDecide) ...[
                        const SizedBox(height: 16),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: CustomerHomeAppearance.of(context)
                                .ctaGradient,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: CustomerHomeAppearance.of(context)
                                .ctaShadows,
                          ),
                          child: FilledButton(
                            key: const Key('approve_estimate_button'),
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              surfaceTintColor: Colors.transparent,
                            ),
                            onPressed: _loading || _submittingDecision
                                ? null
                                : () => _submitDecision('APPROVED'),
                            child: _submittingDecision
                                ? Text(context.tr('Saving…'))
                                : Text(context.tr('Approve Estimate')),
                          ),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton(
                          key: const Key('decline_estimate_button'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: CustomerHomeAppearance.of(context)
                                .error,
                            side: BorderSide(
                              color: CustomerHomeAppearance.of(context).error
                                  .withValues(alpha: 0.45),
                            ),
                            minimumSize: const Size(double.infinity, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: _loading || _submittingDecision
                              ? null
                              : () => _submitDecision('DECLINED'),
                          child: Text(context.tr('Decline Estimate')),
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomerInvoiceCard(ThemeData theme, ServiceInvoiceDetails inv) {
    final badgeText = inv.noPaymentDue
        ? 'No payment due'
        : inv.isPaid
        ? 'Paid'
        : 'Unpaid';
    final badgeBg = inv.isPaid
        ? CustomerHomeAppearance.of(context).emeraldBg
        : CustomerHomeAppearance.of(context).amberBg;
    final badgeFg = inv.isPaid
        ? CustomerHomeAppearance.of(context).emeraldFg
        : CustomerHomeAppearance.of(context).amberFg;
    final badgeBorder = inv.isPaid
        ? CustomerHomeAppearance.of(context).emeraldBorder
        : CustomerHomeAppearance.of(context).amberBorder;
    final stripColor = inv.isPaid
        ? AppTheme.priorityEmeraldStrip
        : CustomerHomeAppearance.of(context).accent;

    return Container(
      key: const Key('customer_invoice_card'),
      decoration: BoxDecoration(
        color: CustomerHomeAppearance.of(context).surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CustomerHomeAppearance.of(context).border),
        boxShadow: CustomerHomeAppearance.of(context).cardShadows,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            key: const Key('invoice_priority_strip'),
            height: 3,
            color: stripColor,
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ChangeFeedback(
                  value: (
                    inv.invoiceId,
                    inv.totalAmount,
                    inv.paymentStatus,
                    inv.amountPaid,
                    inv.remainingBalance,
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Text(
                        context.tr('Final Invoice'),
                        style: theme.textTheme.titleMedium,
                      ),
                      Container(
                        key: const Key('customer_invoice_payment_status'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: badgeBorder),
                        ),
                        child: Text(
                          context.tr(badgeText),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: badgeFg,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  context.id(inv.invoiceNumber),
                  key: const Key('customer_invoice_number'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: CustomerHomeAppearance.of(context).accent,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (inv.lines.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  for (final line in inv.lines) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Text(
                            context.tr(
                              '${line.description} (x${line.quantity})',
                            ),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: CustomerHomeAppearance.of(context).accent,
                            ),
                          ),
                          Text(
                            context.tr(
                              ServiceOrderRepository.formatCurrency(
                                line.lineTotal,
                                inv.currency,
                              ),
                            ),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: CustomerHomeAppearance.of(context).accent,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
                Divider(
                  height: 18,
                  color: CustomerHomeAppearance.of(context).border,
                ),
                _invoiceSummaryRow(
                  theme,
                  'Invoice Total',
                  ServiceOrderRepository.formatCurrency(
                    inv.totalAmount,
                    inv.currency,
                  ),
                  bold: true,
                ),
                _invoiceSummaryRow(
                  theme,
                  'Amount Paid',
                  ServiceOrderRepository.formatCurrency(
                    inv.amountPaid,
                    inv.currency,
                  ),
                ),
                _invoiceSummaryRow(
                  theme,
                  'Remaining Balance',
                  inv.noPaymentDue
                      ? 'No payment due'
                      : ServiceOrderRepository.formatCurrency(
                          inv.remainingBalance,
                          inv.currency,
                        ),
                  bold: true,
                ),
                if (inv.deliveredTo != null) ...[
                  Divider(
                    height: 18,
                    color: CustomerHomeAppearance.of(context).border,
                  ),
                  Text(
                    context.tr('Handed over to ${inv.deliveredTo}'),
                    key: const Key('customer_invoice_delivered_to'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: CustomerHomeAppearance.of(context).accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _invoiceSummaryRow(
    ThemeData theme,
    String label,
    String value, {
    bool bold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 8,
        runSpacing: 2,
        children: [
          Text(
            context.tr(label),
            style: bold
                ? theme.textTheme.bodyMedium?.copyWith(
                    color: CustomerHomeAppearance.of(context).accent,
                    fontWeight: FontWeight.w700,
                  )
                : theme.textTheme.bodySmall,
          ),
          Text(
            context.tr(value),
            style:
                (bold
                        ? theme.textTheme.bodyMedium?.copyWith(
                            color: CustomerHomeAppearance.of(context).accent,
                            fontWeight: FontWeight.w700,
                          )
                        : theme.textTheme.bodySmall?.copyWith(
                            color: CustomerHomeAppearance.of(context).accent,
                            fontWeight: FontWeight.w600,
                          ))
                    ?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
          ),
        ],
      ),
    );
  }

  String _formatKm(int km) {
    final s = km.toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      final rem = s.length - i;
      buf.write(s[i]);
      if (rem > 1 && rem % 3 == 1) buf.write(',');
    }
    return '${buf.toString()} km';
  }
}

class _DecisionPill extends StatelessWidget {
  const _DecisionPill({required this.decision, this.isQuiet = false});

  final EstimateDecisionRecord? decision;
  final bool isQuiet;

  @override
  Widget build(BuildContext context) {
    final String label;
    final Color bg;
    final Color fg;
    final Color border;

    if (decision == null) {
      label = 'Pending Review';
      bg = CustomerHomeAppearance.of(context).amberBg;
      fg = CustomerHomeAppearance.of(context).amberFg;
      border = CustomerHomeAppearance.of(context).amberBorder;
    } else if (decision!.decision == 'APPROVED') {
      label = 'Approved';
      if (isQuiet) {
        bg = CustomerHomeAppearance.of(context).inset;
        fg = CustomerHomeAppearance.of(context).muted;
        border = CustomerHomeAppearance.of(context).border;
      } else {
        bg = CustomerHomeAppearance.of(context).emeraldBg;
        fg = CustomerHomeAppearance.of(context).emeraldFg;
        border = CustomerHomeAppearance.of(context).emeraldBorder;
      }
    } else {
      label = 'Declined';
      bg = CustomerHomeAppearance.of(context).errorSurface;
      fg = CustomerHomeAppearance.of(context).error;
      border = CustomerHomeAppearance.of(context).cancelledBorder;
    }

    return Container(
      key: const Key('details_decision_badge'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Text(
        context.tr(label),
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: fg, fontWeight: FontWeight.w700, fontSize: 12),
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({
    required this.label,
    required this.value,
    this.emphasize = false,
    this.valueKey,
  });

  final String label;
  final String value;
  final bool emphasize;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 2,
      children: [
        Text(
          context.tr(label),
          style: emphasize
              ? theme.textTheme.titleMedium
              : theme.textTheme.bodySmall,
        ),
        Text(
          context.tr(value),
          key: valueKey,
          style:
              (emphasize
                      ? theme.textTheme.titleMedium?.copyWith(
                          color: CustomerHomeAppearance.of(context).accent,
                        )
                      : theme.textTheme.bodyMedium)
                  ?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
        ),
      ],
    );
  }
}

class _DetailsErrorCard extends StatelessWidget {
  const _DetailsErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('details_error_card'),
      decoration: BoxDecoration(
        color: CustomerHomeAppearance.of(context).surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CustomerHomeAppearance.of(context).border),
        boxShadow: CustomerHomeAppearance.of(context).cardShadows,
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 28,
            color: CustomerHomeAppearance.of(context).error,
          ),
          const SizedBox(height: 10),
          Text(
            context.tr('Could not load details'),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(context.errorText(message), style: theme.textTheme.bodySmall),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: onRetry,
            child: Text(context.tr('Try Again')),
          ),
        ],
      ),
    );
  }
}

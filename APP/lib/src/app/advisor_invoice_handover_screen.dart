import '../styles/strings.dart';

import 'dart:math';

import 'package:flutter/material.dart';

import '../components/refresh_surface.dart';
import '../components/status_badge.dart';
import '../storage/auth_repository.dart';
import '../storage/service_order_repository.dart';
import '../styles/customer_home_appearance.dart';
import '../utils/app_enums.dart';

/// Phase 3C Advisor Invoicing, Simulated Local Payment & Vehicle Handover (FR-13 & FR-14).
///
/// Safeguards:
/// - Simulated local payment only (no external gateway, no card numbers stored).
/// - Per-invoice `Idempotency-Key` reused across retries of the same `(amount, method)`
///   after an uncertain/network error, and rotated when amount or method changes.
/// - Always reloads latest invoice state from the server on open/restart before offering
///   another payment attempt.
/// - Option A delivery gate: requires invoice settled (`PAID` / zero remaining balance;
///   zero-cost `0.00` invoices show "No payment due" and allow handover with 0 payments).
/// - Guards all async calls with `sessionGeneration` + `isSessionActive` to discard
///   both stale responses and stale errors after logout or account switching.
class AdvisorInvoiceHandoverScreen extends StatefulWidget {
  const AdvisorInvoiceHandoverScreen({
    super.key,
    required this.serviceOrderId,
    required this.orderNumber,
    required this.initialStatus,
    this.initialFinalCost,
    required this.session,
    required this.sessionGeneration,
    required this.repository,
    this.isSessionActive,
    this.nowUtcProvider,
  });

  final int serviceOrderId;
  final String orderNumber;
  final JobStatus initialStatus;
  final String? initialFinalCost;
  final AuthSession session;
  final int sessionGeneration;
  final ServiceOrderRepository repository;
  final bool Function(int generation, int userId)? isSessionActive;
  final DateTime Function()? nowUtcProvider;

  @override
  State<AdvisorInvoiceHandoverScreen> createState() =>
      _AdvisorInvoiceHandoverScreenState();
}

class _AdvisorInvoiceHandoverScreenState
    extends State<AdvisorInvoiceHandoverScreen> {
  static const List<String> _paymentMethods = [
    'CASH',
    'CARD',
    'WALLET',
    'BANK_TRANSFER',
  ];

  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _receiverController = TextEditingController();
  final Random _rng = Random();

  bool _loading = true;
  bool _hasData = false;
  String? _readError;
  bool get _writing =>
      _submittingInvoice || _submittingPayment || _submittingDelivery;
  bool get _locked => _loading || _writing || _readError != null;
  bool _submittingInvoice = false;
  bool _submittingPayment = false;
  bool _submittingDelivery = false;
  String? _error;
  String? _bannerMessage;
  ServiceInvoiceDetails? _invoice;
  late JobStatus _orderStatus;

  String _selectedMethod = 'CASH';

  // Safeguard 3: Reuse the exact same Idempotency-Key across retries of the
  // same (amount, method) attempt; rotate only when amount or method changes.
  String? _pendingPaymentKey;
  String? _pendingKeyAmount;
  String? _pendingKeyMethod;

  bool _stillValidSession() {
    if (!mounted) return false;
    final check = widget.isSessionActive;
    if (check == null) return true;
    return check(widget.sessionGeneration, widget.session.userId);
  }

  DateTime? get _nowUtc => widget.nowUtcProvider?.call();

  String _generateKey() {
    final ts = DateTime.now().toUtc().millisecondsSinceEpoch;
    final rand = _rng.nextInt(999999).toString().padLeft(6, '0');
    return 'pay-${widget.serviceOrderId}-$ts-$rand';
  }

  String _getOrCreatePaymentKey(String normalizedAmount, String method) {
    if (_pendingPaymentKey != null &&
        _pendingKeyAmount == normalizedAmount &&
        _pendingKeyMethod == method) {
      return _pendingPaymentKey!;
    }
    _pendingPaymentKey = _generateKey();
    _pendingKeyAmount = normalizedAmount;
    _pendingKeyMethod = method;
    return _pendingPaymentKey!;
  }

  void _clearPendingPaymentKey() {
    _pendingPaymentKey = null;
    _pendingKeyAmount = null;
    _pendingKeyMethod = null;
  }

  @override
  void initState() {
    super.initState();
    _orderStatus = widget.initialStatus;
    _loadInvoice();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _receiverController.dispose();
    super.dispose();
  }

  Future<void> _loadInvoice() async {
    if (!_stillValidSession()) return;
    setState(() {
      _loading = true;
      _readError = null;
      _error = null;
    });
    try {
      final fetched = await widget.repository.fetchInvoice(
        token: widget.session.token,
        serviceOrderId: widget.serviceOrderId,
        allowNotFound: true,
        nowUtc: _nowUtc,
      );
      if (!_stillValidSession()) return;
      setState(() {
        _invoice = fetched;
        if (fetched != null) {
          _orderStatus = fetched.orderStatus;
          if (!fetched.isPaid && !fetched.noPaymentDue) {
            _amountController.text = fetched.remainingBalance;
          }
        }
        _clearPendingPaymentKey();
        _hasData = true;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!_stillValidSession()) return;
      setState(() {
        _readError = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!_stillValidSession()) return;
      setState(() {
        _readError = 'Unable to load invoice details.';
        _loading = false;
      });
    }
  }

  Future<void> _handleGenerateInvoice() async {
    if (_locked) return;
    setState(() {
      _submittingInvoice = true;
      _error = null;
      _bannerMessage = null;
    });
    try {
      final created = await widget.repository.generateInvoice(
        token: widget.session.token,
        serviceOrderId: widget.serviceOrderId,
        nowUtc: _nowUtc,
      );
      if (!_stillValidSession()) return;
      setState(() {
        _invoice = created;
        _orderStatus = created.orderStatus;
        if (!created.isPaid && !created.noPaymentDue) {
          _amountController.text = created.remainingBalance;
        }
        _clearPendingPaymentKey();
        _bannerMessage =
            'Invoice ${context.id(created.invoiceNumber)} generated.';
        _submittingInvoice = false;
      });
    } on ApiException catch (e) {
      if (!_stillValidSession()) return;
      setState(() {
        _error = e.message;
        _submittingInvoice = false;
      });
    } catch (_) {
      if (!_stillValidSession()) return;
      setState(() {
        _error = 'Unable to generate invoice.';
        _submittingInvoice = false;
      });
    }
  }

  Future<void> _handleRecordPayment() async {
    if (_locked || _invoice == null) return;
    final rawAmount = _amountController.text.trim();
    if (rawAmount.isEmpty) {
      setState(() => _error = 'Enter a positive payment amount.');
      return;
    }

    final idemKey = _getOrCreatePaymentKey(rawAmount, _selectedMethod);
    setState(() {
      _submittingPayment = true;
      _error = null;
      _bannerMessage = null;
    });

    try {
      final res = await widget.repository.recordSimulatedPayment(
        token: widget.session.token,
        serviceOrderId: widget.serviceOrderId,
        idempotencyKey: idemKey,
        amount: rawAmount,
        paymentMethod: _selectedMethod,
        nowUtc: _nowUtc,
      );
      if (!_stillValidSession()) return;
      _clearPendingPaymentKey();
      setState(() {
        _invoice = res.invoice;
        _orderStatus = res.invoice.orderStatus;
        if (!res.invoice.isPaid && !res.invoice.noPaymentDue) {
          _amountController.text = res.invoice.remainingBalance;
        } else {
          _amountController.clear();
        }
        _bannerMessage = res.replayed
            ? 'Payment already recorded (idempotent retry confirmed).'
            : 'Simulated local payment recorded.';
        _submittingPayment = false;
      });
    } on ApiException catch (e) {
      if (!_stillValidSession()) return;
      // Preserve _pendingPaymentKey on uncertain/network errors (statusCode == null)
      // so tapping Record Payment again safely replays with the exact same key.
      if (e.statusCode != null) {
        _clearPendingPaymentKey();
      }
      setState(() {
        _error = e.message;
        _submittingPayment = false;
      });
    } catch (_) {
      if (!_stillValidSession()) return;
      setState(() {
        _error = 'Unable to record simulated payment. Retry safely.';
        _submittingPayment = false;
      });
    }
  }

  Future<void> _handleDeliver() async {
    if (_locked || _invoice == null) return;
    final receiver = _receiverController.text.trim();
    if (receiver.isEmpty) {
      setState(() => _error = 'Receiver name is required before handover.');
      return;
    }

    setState(() {
      _submittingDelivery = true;
      _error = null;
      _bannerMessage = null;
    });

    try {
      final res = await widget.repository.deliverServiceOrder(
        token: widget.session.token,
        serviceOrderId: widget.serviceOrderId,
        receiverName: receiver,
        nowUtc: _nowUtc,
      );
      if (!_stillValidSession()) return;
      setState(() {
        _orderStatus = res.status;
        if (res.invoice != null) {
          _invoice = res.invoice;
        }
        _bannerMessage = 'Vehicle delivered to ${res.deliveredTo ?? receiver}.';
        _submittingDelivery = false;
      });
    } on ApiException catch (e) {
      if (!_stillValidSession()) return;
      setState(() {
        _error = e.message;
        _submittingDelivery = false;
      });
    } catch (_) {
      if (!_stillValidSession()) return;
      setState(() {
        _error = 'Unable to complete vehicle handover.';
        _submittingDelivery = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inv = _invoice;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          context.tr('Invoice & Handover • ${context.id(widget.orderNumber)}'),
        ),
        actions: [
          IconButton(
            key: const Key('advisor_invoice_refresh'),
            tooltip: context.tr('Refresh'),
            onPressed: _loading || _writing ? null : _loadInvoice,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshSurface(
        refreshing: _hasData && _loading,
        error: _hasData ? _readError : null,
        onRetry: () => _loadInvoice(),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Order header
              _card(
                child: Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusBadge(status: _orderStatus),
                    Text(
                      context.id(widget.orderNumber),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (widget.initialFinalCost != null && inv == null)
                      Text(
                        context.tr(
                          'Final Cost: ${ServiceOrderRepository.formatCurrency(widget.initialFinalCost!, 'EGP')}',
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: CustomerHomeAppearance.of(context).accent,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
              ),
              if (_bannerMessage != null) ...[
                const SizedBox(height: 10),
                Container(
                  key: const Key('advisor_invoice_banner'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: CustomerHomeAppearance.of(context).invoiceSuccessBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: CustomerHomeAppearance.of(context)
                          .invoiceSuccessBorder,
                    ),
                  ),
                  child: Text(
                    context.tr(_bannerMessage!),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: CustomerHomeAppearance.of(context)
                          .invoiceSuccessFg,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              if (_error != null || (!_hasData && _readError != null)) ...[
                const SizedBox(height: 10),
                Container(
                  key: const Key('advisor_invoice_error'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: CustomerHomeAppearance.of(context).invoiceErrorBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: CustomerHomeAppearance.of(context)
                          .invoiceErrorBorder,
                    ),
                  ),
                  child: Text(
                    context.errorText(_error ?? _readError!),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: CustomerHomeAppearance.of(context).invoiceErrorFg,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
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
              else if (!_hasData)
                const SizedBox.shrink()
              else if (inv == null)
                _buildNoInvoiceCard(theme)
              else ...[
                _buildInvoiceSummaryCard(theme, inv),
                if (inv.orderStatus == JobStatus.completed &&
                    !inv.isPaid &&
                    !inv.noPaymentDue) ...[
                  const SizedBox(height: 12),
                  if (!const bool.fromEnvironment('dart.vm.product'))
                    _buildPaymentCard(theme, inv)
                  else
                    Text(
                      context.tr(
                        'Payment is handled by the workshop. Handover requires confirmed settlement.',
                      ),
                    ),
                ],
                const SizedBox(height: 12),
                _buildHandoverCard(theme, inv),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNoInvoiceCard(ThemeData theme) {
    return _card(
      key: const Key('advisor_no_invoice_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.tr('Step 1: Generate Invoice'),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            context.tr(
              'Creates one invoice strictly from the order\'s persisted actual final cost (discount fixed at 0.00).',
            ),
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            key: const Key('generate_invoice_button'),
            onPressed: _locked ? null : _handleGenerateInvoice,
            style: FilledButton.styleFrom(
              backgroundColor: CustomerHomeAppearance.of(context).actionFill,
              foregroundColor: CustomerHomeAppearance.of(context).onAction,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            icon: _submittingInvoice
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: CustomerHomeAppearance.of(context).onAction,
                    ),
                  )
                : const Icon(Icons.receipt_long_rounded, size: 18),
            label: Text(
              context.tr(
                _submittingInvoice ? 'Generating...' : 'Generate Invoice',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInvoiceSummaryCard(ThemeData theme, ServiceInvoiceDetails inv) {
    final badgeText = inv.noPaymentDue
        ? 'No payment due'
        : inv.isPaid
        ? 'Paid'
        : 'Unpaid';
    final badgeBg = inv.isPaid
        ? CustomerHomeAppearance.of(context).invoiceSuccessBg
        : CustomerHomeAppearance.of(context).invoiceDueBg;
    final badgeFg = inv.isPaid
        ? CustomerHomeAppearance.of(context).invoiceSuccessFg
        : CustomerHomeAppearance.of(context).invoiceDueFg;

    return _card(
      key: const Key('advisor_invoice_summary_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  context.id(inv.invoiceNumber),
                  key: const Key('advisor_invoice_number'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Container(
                key: const Key('advisor_invoice_payment_badge'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(999),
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
          const SizedBox(height: 12),
          for (final line in inv.lines) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      context.tr('${line.description} (x${line.quantity})'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: CustomerHomeAppearance.of(context).accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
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
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
          Divider(height: 18, color: CustomerHomeAppearance.of(context).border),
          _amountRow(
            theme,
            'Services Total',
            ServiceOrderRepository.formatCurrency(
              inv.servicesTotal,
              inv.currency,
            ),
          ),
          _amountRow(
            theme,
            'Parts Total',
            ServiceOrderRepository.formatCurrency(inv.partsTotal, inv.currency),
          ),
          _amountRow(
            theme,
            'Discount',
            ServiceOrderRepository.formatCurrency(inv.discount, inv.currency),
          ),
          const SizedBox(height: 4),
          _amountRow(
            theme,
            'Invoice Total',
            ServiceOrderRepository.formatCurrency(
              inv.totalAmount,
              inv.currency,
            ),
            bold: true,
          ),
          Divider(height: 18, color: CustomerHomeAppearance.of(context).border),
          _amountRow(
            theme,
            'Amount Paid',
            ServiceOrderRepository.formatCurrency(inv.amountPaid, inv.currency),
          ),
          _amountRow(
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
          if (inv.payments.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              context.tr('Recorded Local Payments (${inv.payments.length})'),
              style: theme.textTheme.labelMedium?.copyWith(
                color: CustomerHomeAppearance.of(context).accent,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            for (final p in inv.payments)
              Text(
                context.tr(
                  '• ${ServiceOrderRepository.formatCurrency(p.amount, inv.currency)} (${context.tr(p.paymentMethod)})',
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildPaymentCard(ThemeData theme, ServiceInvoiceDetails inv) {
    return _card(
      key: const Key('advisor_payment_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.tr('Step 2: Record Simulated Local Payment'),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            context.tr(
              'Simulated local workshop payment — no external payment gateway or card processing.',
            ),
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('payment_amount_field'),
            enabled: !_locked,
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: context.tr('Amount (${inv.currency})'),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const Key('payment_method_dropdown'),
            initialValue: _selectedMethod,
            decoration: InputDecoration(
              labelText: context.tr('Payment Method'),
              border: OutlineInputBorder(),
              isDense: true,
            ),
            items: _paymentMethods
                .map(
                  (m) => DropdownMenuItem(value: m, child: Text(context.tr(m))),
                )
                .toList(),
            onChanged: _locked
                ? null
                : (v) {
                    if (v != null) {
                      setState(() => _selectedMethod = v);
                    }
                  },
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            key: const Key('record_payment_button'),
            onPressed: _locked ? null : _handleRecordPayment,
            style: FilledButton.styleFrom(
              backgroundColor: CustomerHomeAppearance.of(context).actionFill,
              foregroundColor: CustomerHomeAppearance.of(context).onAction,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            icon: _submittingPayment
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: CustomerHomeAppearance.of(context).onAction,
                    ),
                  )
                : const Icon(Icons.payments_outlined, size: 18),
            label: Text(
              context.tr(
                _submittingPayment
                    ? 'Recording...'
                    : 'Record Simulated Payment',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHandoverCard(ThemeData theme, ServiceInvoiceDetails inv) {
    if (inv.isDelivered) {
      return _card(
        key: const Key('advisor_delivered_summary_card'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('Vehicle Handover Complete'),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              context.tr(
                'Delivered to: ${inv.deliveredTo ?? 'Recorded receiver'}',
              ),
              key: const Key('advisor_delivered_to_text'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: CustomerHomeAppearance.of(context).accent,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (inv.deliveredAtLabel != null) ...[
              const SizedBox(height: 4),
              Text(
                context.tr('Handover time: ${inv.deliveredAtLabel}'),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ],
        ),
      );
    }

    final canDeliver = inv.orderStatus == JobStatus.completed && inv.isPaid;

    return _card(
      key: const Key('advisor_handover_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.tr('Step 3: Vehicle Handover (Delivered)'),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            context.tr(
              canDeliver
                  ? (inv.noPaymentDue
                        ? 'No payment due. Enter receiver name to complete vehicle handover.'
                        : 'Invoice is settled. Enter receiver name to complete vehicle handover.')
                  : 'Invoice must be settled (Paid) before completing vehicle handover.',
            ),
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('receiver_name_field'),
            controller: _receiverController,
            enabled: canDeliver && !_locked,
            decoration: InputDecoration(
              labelText: context.tr('Receiver Name'),
              hintText: context.tr('Full name of person collecting vehicle'),
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            key: const Key('complete_handover_button'),
            onPressed: (canDeliver && !_locked) ? _handleDeliver : null,
            style: FilledButton.styleFrom(
              backgroundColor: CustomerHomeAppearance.of(context).actionFill,
              foregroundColor: CustomerHomeAppearance.of(context).onAction,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            icon: _submittingDelivery
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: CustomerHomeAppearance.of(context).onAction,
                    ),
                  )
                : const Icon(Icons.key_rounded, size: 18),
            label: Text(
              context.tr(
                _submittingDelivery
                    ? 'Completing Handover...'
                    : 'Complete Handover (Delivered)',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _amountRow(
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

  Widget _card({Key? key, required Widget child}) {
    return Container(
      key: key,
      decoration: BoxDecoration(
        color: CustomerHomeAppearance.of(context).surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CustomerHomeAppearance.of(context).border),
        boxShadow: CustomerHomeAppearance.of(context).cardShadows,
      ),
      padding: const EdgeInsets.all(16),
      child: child,
    );
  }
}

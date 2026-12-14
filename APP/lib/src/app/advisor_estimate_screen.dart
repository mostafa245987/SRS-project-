import '../styles/strings.dart';

import 'package:flutter/material.dart';

import '../components/refresh_surface.dart';
import '../storage/auth_repository.dart';
import '../storage/service_order_repository.dart';
import '../styles/customer_home_appearance.dart';

class _DraftLine {
  _DraftLine({
    required this.lineType,
    this.serviceTypeId,
    this.serviceOrderItemId,
    required this.description,
    required this.quantity,
    required this.unitPrice,
  });

  final String lineType; // 'SERVICE' or 'PART'
  final int? serviceTypeId;
  final int? serviceOrderItemId;
  final String description;
  final String quantity;
  final String unitPrice;
}

/// Phase 2B Service Advisor Estimate Editor (FR-06 & FR-07).
/// - Adds catalogue services (`service_types`) and estimated parts/materials.
/// - Sends `expectedVersionNumber` + `expectedVersionHash` for optimistic
///   concurrency; reloads cleanly on `409 STALE_ESTIMATE` without auto-submitting.
/// - Warns when publishing a revision will reset an existing customer decision.
class AdvisorEstimateScreen extends StatefulWidget {
  const AdvisorEstimateScreen({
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
  State<AdvisorEstimateScreen> createState() => _AdvisorEstimateScreenState();
}

class _AdvisorEstimateScreenState extends State<AdvisorEstimateScreen> {
  final _notesController = TextEditingController();
  final _partDescController = TextEditingController();
  final _partQtyController = TextEditingController(text: '1');
  final _partPriceController = TextEditingController();

  bool _loading = true;
  bool _hasData = false;
  bool get _writing => _saving;
  bool get _locked => _loading || _writing || _loadError != null;
  bool _saving = false;
  String? _loadError;
  String? _bannerMessage;
  bool _bannerIsError = false;

  String _currency = 'EGP';
  List<ServiceTypeOption> _serviceTypes = const [];
  ServiceTypeOption? _selectedServiceType;
  ServiceOrderEstimate? _existingEstimate;
  final List<_DraftLine> _lines = [];

  bool _stillValidSession() {
    if (!mounted) return false;
    final check = widget.isSessionActive;
    if (check == null) return true;
    return check(widget.sessionGeneration, widget.session.userId);
  }

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _notesController.dispose();
    _partDescController.dispose();
    _partQtyController.dispose();
    _partPriceController.dispose();
    super.dispose();
  }

  Future<void> _loadData({bool keepBanner = false}) async {
    if (!_stillValidSession()) return;
    setState(() {
      _loading = true;
      _loadError = null;
      if (!keepBanner) _bannerMessage = null;
    });

    try {
      final results = await Future.wait([
        widget.repository.fetchServiceTypes(token: widget.session.token),
        widget.repository.fetchServiceOrderDetails(
          token: widget.session.token,
          serviceOrderId: widget.serviceOrderId,
        ),
      ]);
      if (!_stillValidSession()) return;
      final svcCatalog =
          results[0]
              as ({String currency, List<ServiceTypeOption> serviceTypes});
      final details = results[1] as ServiceOrderDetails;
      final est = details.estimate;

      _lines.clear();
      if (est != null) {
        for (final item in est.items) {
          _lines.add(
            _DraftLine(
              lineType: item.lineType,
              serviceTypeId: item.serviceTypeId,
              serviceOrderItemId: item.serviceOrderItemId,
              description: item.description,
              quantity: item.quantity,
              unitPrice: item.unitPrice,
            ),
          );
        }
        _notesController.text = est.customerNotes ?? '';
      } else {
        _notesController.clear();
      }

      setState(() {
        _currency = svcCatalog.currency;
        _serviceTypes = svcCatalog.serviceTypes;
        _selectedServiceType = _serviceTypes.isNotEmpty
            ? _serviceTypes.first
            : null;
        _existingEstimate = est;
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
        _loadError = 'Unable to load estimate editor.';
        _loading = false;
      });
    }
  }

  void _addSelectedService() {
    final svc = _selectedServiceType;
    if (svc == null) return;
    final alreadyExists = _lines.any(
      (l) => l.lineType == 'SERVICE' && l.serviceTypeId == svc.serviceTypeId,
    );
    if (alreadyExists) {
      setState(() {
        _bannerMessage =
            '${svc.name} is already in this estimate. Duplicate catalogue service lines are not supported.';
        _bannerIsError = true;
      });
      return;
    }
    setState(() {
      _lines.add(
        _DraftLine(
          lineType: 'SERVICE',
          serviceTypeId: svc.serviceTypeId,
          description: svc.name,
          quantity: '1',
          unitPrice: svc.standardPrice,
        ),
      );
      _bannerMessage = null;
    });
  }

  void _addPartLine() {
    final desc = _partDescController.text.trim();
    final qty = _partQtyController.text.trim();
    final price = _partPriceController.text.trim();
    final decRe = RegExp(r'^\d+(?:\.\d{1,2})?$');
    if (desc.isEmpty || !decRe.hasMatch(qty) || !decRe.hasMatch(price)) {
      setState(() {
        _bannerMessage = 'Enter part description, valid quantity, and exact price (e.g. 450.00).';
        _bannerIsError = true;
      });
      return;
    }
    setState(() {
      _lines.add(
        _DraftLine(
          lineType: 'PART',
          description: desc,
          quantity: qty,
          unitPrice: price,
        ),
      );
      _partDescController.clear();
      _partQtyController.text = '1';
      _partPriceController.clear();
      _bannerMessage = null;
    });
  }

  Future<void> _publishEstimate() async {
    if (_locked) return;
    if (_lines.isEmpty) {
      setState(() {
        _bannerMessage =
            'Add at least one service or part line before publishing.';
        _bannerIsError = true;
      });
      return;
    }

    setState(() {
      _saving = true;
      _bannerMessage = null;
    });

    final baseVersion = _existingEstimate?.versionNumber ?? 0;
    final baseHash = _existingEstimate?.versionHash;

    try {
      final saved = await widget.repository.publishEstimate(
        token: widget.session.token,
        serviceOrderId: widget.serviceOrderId,
        expectedVersionNumber: baseVersion,
        expectedVersionHash: baseHash,
        customerNotes: _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
        items: _lines
            .map(
              (l) => {
                'lineType': l.lineType,
                'serviceTypeId': ?l.serviceTypeId,
                'serviceOrderItemId': ?l.serviceOrderItemId,
                'description': l.description,
                'quantity': l.quantity,
                'unitPrice': l.unitPrice,
              },
            )
            .toList(),
      );
      if (!_stillValidSession()) return;
      _lines
        ..clear()
        ..addAll(
          saved.items.map(
            (item) => _DraftLine(
              lineType: item.lineType,
              serviceTypeId: item.serviceTypeId,
              serviceOrderItemId: item.serviceOrderItemId,
              description: item.description,
              quantity: item.quantity,
              unitPrice: item.unitPrice,
            ),
          ),
        );
      setState(() {
        _existingEstimate = saved;
        _saving = false;
        _bannerMessage =
            'Published Revision v${saved.versionNumber} (${ServiceOrderRepository.formatCurrency(saved.total, saved.currency)}).';
        _bannerIsError = false;
      });
    } on ApiException catch (e) {
      if (!_stillValidSession()) return;
      if (e.isStaleEstimate || e.isLegacyResolutionBlocked) {
        setState(() {
          _saving = false;
          _bannerMessage = e.isLegacyResolutionBlocked ? e.message : 'Estimate changed on the server. Review the latest revision before saving again.';
          _bannerIsError = true;
        });
        await _loadData(keepBanner: true);
        return;
      }
      setState(() {
        _saving = false;
        _bannerMessage = e.message;
        _bannerIsError = true;
      });
    } catch (_) {
      if (!_stillValidSession()) return;
      setState(() {
        _saving = false;
        _bannerMessage = 'Unable to publish estimate.';
        _bannerIsError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasPriorDecision = _existingEstimate?.currentDecision != null;
    final isEditBlocked = _existingEstimate?.editable == false;
    final controlsDisabled = _locked || isEditBlocked;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Estimate • ${context.id(widget.orderNumber)}')),
      ),
      body: RefreshSurface(
        refreshing: _hasData && _loading,
        error: _hasData ? _loadError : null,
        onRetry: () => _loadData(),
        child: SingleChildScrollView(
          key: const Key('advisor_estimate_scroll_view'),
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
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.errorText(_loadError!),
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () => _loadData(),
                          child: Text(context.tr('Try Again')),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isEditBlocked) ...[
                      Container(
                        key: const Key('advisor_edit_blocked_banner'),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: CustomerHomeAppearance.of(context)
                              .errorSurface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          context.tr(
                            _existingEstimate?.editBlockedReason ?? 'This estimate cannot be edited right now because underlying order items could not be matched uniquely.',
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: CustomerHomeAppearance.of(context).error,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (hasPriorDecision) ...[
                      Container(
                        key: const Key('advisor_reset_decision_warning'),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: CustomerHomeAppearance.of(context)
                              .warningSurface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          context.tr(
                            'Customer already ${_existingEstimate!.currentDecision!.decision.toLowerCase()} v${_existingEstimate!.versionNumber}. Publishing a new revision will reset approval to Pending Review.',
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: CustomerHomeAppearance.of(context).warning,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_bannerMessage != null) ...[
                      Container(
                        key: const Key('advisor_estimate_banner'),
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
                      const SizedBox(height: 12),
                    ],
                    // Catalogue Service Picker (FR-06)
                    Container(
                      decoration: BoxDecoration(
                        color: CustomerHomeAppearance.of(context).surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: CustomerHomeAppearance.of(context).border,
                        ),
                        boxShadow: CustomerHomeAppearance.of(context)
                            .cardShadows,
                      ),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            context.tr('Add Catalogue Service (FR-06)'),
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<ServiceTypeOption>(
                            key: const Key('estimate_service_dropdown'),
                            initialValue: _selectedServiceType,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: context.tr('Service Type'),
                              border: OutlineInputBorder(),
                            ),
                            items: _serviceTypes
                                .map(
                                  (s) => DropdownMenuItem(
                                    value: s,
                                    child: Text(
                                      context.tr(
                                        '${s.name} ($_currency ${s.standardPrice})',
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: controlsDisabled
                                ? null
                                : (v) =>
                                      setState(() => _selectedServiceType = v),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            key: const Key('add_service_line_button'),
                            onPressed: controlsDisabled
                                ? null
                                : _addSelectedService,
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: Text(context.tr('Add Service Line')),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Estimated Part Line Entry (FR-07)
                    Container(
                      decoration: BoxDecoration(
                        color: CustomerHomeAppearance.of(context).surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: CustomerHomeAppearance.of(context).border,
                        ),
                        boxShadow: CustomerHomeAppearance.of(context)
                            .cardShadows,
                      ),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            context.tr('Add Estimated Part / Material'),
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            key: const Key('part_desc_field'),
                            controller: _partDescController,
                            decoration: InputDecoration(
                              labelText: context.tr('Part Description'),
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: const Key('part_qty_field'),
                                  controller: _partQtyController,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  decoration: InputDecoration(
                                    labelText: context.tr('Qty'),
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  key: const Key('part_price_field'),
                                  controller: _partPriceController,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  decoration: InputDecoration(
                                    labelText: context.tr(
                                      'Unit Price ($_currency)',
                                    ),
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            key: const Key('add_part_line_button'),
                            onPressed: controlsDisabled ? null : _addPartLine,
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: Text(context.tr('Add Part Line')),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Current Draft Lines & Publish
                    Container(
                      decoration: BoxDecoration(
                        color: CustomerHomeAppearance.of(context).surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: CustomerHomeAppearance.of(context).border,
                        ),
                        boxShadow: CustomerHomeAppearance.of(context)
                            .cardShadows,
                      ),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            context.tr('Estimate Lines (${_lines.length})'),
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          if (_lines.isEmpty)
                            Text(
                              context.tr('No lines added yet.'),
                              style: theme.textTheme.bodySmall,
                            )
                          else
                            ..._lines.asMap().entries.map((entry) {
                              final idx = entry.key;
                              final l = entry.value;
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(context.tr(l.description)),
                                subtitle: Text(
                                  context.tr(
                                    '${l.lineType} • Qty ${l.quantity} × $_currency ${l.unitPrice}',
                                  ),
                                ),
                                trailing: IconButton(
                                  key: Key('remove_line_$idx'),
                                  icon: Icon(
                                    Icons.delete_outline,
                                    color: CustomerHomeAppearance.of(context)
                                        .error,
                                  ),
                                  onPressed: controlsDisabled
                                      ? null
                                      : () => setState(
                                          () => _lines.removeAt(idx),
                                        ),
                                ),
                              );
                            }),
                          const SizedBox(height: 10),
                          TextField(
                            key: const Key('estimate_customer_notes_field'),
                            controller: _notesController,
                            maxLines: 2,
                            decoration: InputDecoration(
                              labelText: context.tr(
                                'Customer-Facing Notes (Optional)',
                              ),
                              border: OutlineInputBorder(),
                            ),
                          ),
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
                              key: const Key('publish_estimate_button'),
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.transparent,
                                shadowColor: Colors.transparent,
                                surfaceTintColor: Colors.transparent,
                              ),
                              onPressed: controlsDisabled
                                  ? null
                                  : _publishEstimate,
                              child: _saving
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
                                  : Text(
                                      context.tr(
                                        _existingEstimate == null
                                            ? 'Publish Estimate'
                                            : 'Publish Revised Estimate',
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

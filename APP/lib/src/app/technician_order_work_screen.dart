import '../styles/strings.dart';

import 'package:flutter/material.dart';

import '../components/refresh_surface.dart';
import '../components/status_badge.dart';
import '../storage/auth_repository.dart';
import '../storage/service_order_repository.dart';
import '../styles/customer_home_appearance.dart';
import '../utils/app_enums.dart';

/// Phase 3A (FR-09): Technician Order Work Logs & Service Checklist Screen.
/// - Displays zero pricing fields.
/// - Enforces strict forward-only checklist transitions (`PLANNED -> IN_PROGRESS -> DONE`).
/// - Keeps `CANCELLED` items completely read-only.
/// - Supports partial PATCH (notes/labor updates preserve status; status updates preserve notes/labor).
/// - Discards both stale data AND stale errors when `sessionGeneration` changes.
class TechnicianOrderWorkScreen extends StatefulWidget {
  const TechnicianOrderWorkScreen({
    super.key,
    required this.serviceOrderId,
    required this.orderNumber,
    required this.session,
    required this.sessionGeneration,
    required this.repository,
    this.isSessionActive,
    this.nowUtcProvider,
  });

  final int serviceOrderId;
  final String orderNumber;
  final AuthSession session;
  final int sessionGeneration;
  final ServiceOrderRepository repository;
  final bool Function(int generation, int userId)? isSessionActive;
  final DateTime Function()? nowUtcProvider;

  @override
  State<TechnicianOrderWorkScreen> createState() =>
      _TechnicianOrderWorkScreenState();
}

class _TechnicianOrderWorkScreenState extends State<TechnicianOrderWorkScreen> {
  final _activityController = TextEditingController();
  final _diagnosticController = TextEditingController();
  final _partQtyController = TextEditingController(text: '1');

  bool _loading = true;
  bool _hasData = false;
  bool get _writing =>
      _submittingLog || _partBusy || _completing || _updatingItemId != null;
  bool get _locked => _loading || _writing || _loadError != null;
  bool _submittingLog = false;
  bool _partBusy = false;
  bool _completing = false;
  int? _updatingItemId;
  String? _loadError;
  String? _bannerMessage;
  bool _bannerIsError = false;
  TechnicianOrderWorkDetails? _details;
  List<OrderPartUsage> _orderParts = const [];
  List<SparePartOption> _catalogParts = const [];
  SparePartOption? _selectedPart;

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
    _loadWork();
  }

  @override
  void dispose() {
    _activityController.dispose();
    _diagnosticController.dispose();
    _partQtyController.dispose();
    super.dispose();
  }

  Future<void> _loadWork({bool keepBanner = false}) async {
    if (!_stillValidSession()) return;
    setState(() {
      _loading = true;
      _loadError = null;
      if (!keepBanner) _bannerMessage = null;
    });

    try {
      final results = await Future.wait([
        widget.repository.fetchTechnicianOrderWork(
          token: widget.session.token,
          serviceOrderId: widget.serviceOrderId,
          nowUtc: _nowUtc,
        ),
        widget.repository.fetchOrderParts(
          token: widget.session.token,
          serviceOrderId: widget.serviceOrderId,
        ),
        widget.repository.fetchParts(token: widget.session.token),
      ]);
      if (!_stillValidSession()) return;
      final fetched = results[0] as TechnicianOrderWorkDetails;
      final partsRes =
          results[1] as ({JobStatus orderStatus, List<OrderPartUsage> parts});
      final catalog = results[2] as List<SparePartOption>;
      setState(() {
        _details = fetched;
        _orderParts = partsRes.parts;
        _catalogParts = catalog;
        if (_selectedPart == null && catalog.isNotEmpty) {
          _selectedPart = catalog.first;
        } else if (_selectedPart != null) {
          final match = catalog.where((c) => c.partId == _selectedPart!.partId);
          _selectedPart = match.isNotEmpty
              ? match.first
              : (catalog.isNotEmpty ? catalog.first : null);
        }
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
        _loadError = 'Unable to load order work details.';
        _loading = false;
      });
    }
  }

  String? _nextForwardStatus(String current) {
    if (current == 'PLANNED') return 'IN_PROGRESS';
    if (current == 'IN_PROGRESS') return 'DONE';
    return null;
  }

  String _nextForwardLabel(String current) {
    if (current == 'PLANNED') return 'Start Item';
    if (current == 'IN_PROGRESS') return 'Mark Done';
    return '';
  }

  Future<void> _advanceItemStatus(TechnicianChecklistItem item) async {
    final nextStatus = _nextForwardStatus(item.workStatus);
    if (nextStatus == null || _locked || !_stillValidSession()) {
      return;
    }

    setState(() {
      _updatingItemId = item.itemId;
      _bannerMessage = null;
    });

    try {
      final updated = await widget.repository.updateChecklistItem(
        token: widget.session.token,
        serviceOrderId: widget.serviceOrderId,
        itemId: item.itemId,
        workStatus: nextStatus,
      );
      if (!_stillValidSession()) return;
      _replaceItem(updated);
      setState(() {
        _updatingItemId = null;
        _bannerMessage =
            '${updated.serviceName} updated to ${_statusLabel(updated.workStatus)}.';
        _bannerIsError = false;
      });
    } on ApiException catch (e) {
      if (!_stillValidSession()) return;
      setState(() {
        _updatingItemId = null;
        _bannerMessage = e.message;
        _bannerIsError = true;
      });
    } catch (_) {
      if (!_stillValidSession()) return;
      setState(() {
        _updatingItemId = null;
        _bannerMessage = 'Unable to update checklist item.';
        _bannerIsError = true;
      });
    }
  }

  Future<void> _openNotesLaborSheet(TechnicianChecklistItem item) async {
    if (_locked || item.workStatus == 'CANCELLED' || !_stillValidSession()) {
      return;
    }

    final result = await showModalBottomSheet<({String labor, String notes})>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: CustomerHomeAppearance.of(context).surface,
      builder: (_) => _NotesLaborSheet(
        serviceName: item.serviceName,
        statusLabel: _statusLabel(item.workStatus),
        initialLabor: item.laborMinutes?.toString() ?? '',
        initialNotes: item.workNotes ?? '',
      ),
    );

    if (result == null || _locked || !_stillValidSession()) return;

    final rawLabor = result.labor.trim();
    final rawNotes = result.notes.trim();

    int? parsedLabor;
    if (rawLabor.isNotEmpty) {
      parsedLabor = int.tryParse(rawLabor);
      if (parsedLabor == null || parsedLabor < 0) {
        setState(() {
          _bannerMessage = 'Labor minutes must be a non-negative whole number.';
          _bannerIsError = true;
        });
        return;
      }
    }

    setState(() {
      _updatingItemId = item.itemId;
      _bannerMessage = null;
    });

    try {
      // Notes/labor-only PATCH: omits workStatus so server preserves current status!
      final updated = await widget.repository.updateChecklistItem(
        token: widget.session.token,
        serviceOrderId: widget.serviceOrderId,
        itemId: item.itemId,
        includeLaborMinutes: true,
        laborMinutes: parsedLabor,
        includeWorkNotes: true,
        workNotes: rawNotes.isEmpty ? null : rawNotes,
      );
      if (!_stillValidSession()) return;
      _replaceItem(updated);
      setState(() {
        _updatingItemId = null;
        _bannerMessage = 'Saved labor & notes for ${updated.serviceName}.';
        _bannerIsError = false;
      });
    } on ApiException catch (e) {
      if (!_stillValidSession()) return;
      setState(() {
        _updatingItemId = null;
        _bannerMessage = e.message;
        _bannerIsError = true;
      });
    } catch (_) {
      if (!_stillValidSession()) return;
      setState(() {
        _updatingItemId = null;
        _bannerMessage = 'Unable to save item notes.';
        _bannerIsError = true;
      });
    }
  }

  Future<void> _submitWorkLog() async {
    if (_locked || !_stillValidSession()) return;
    final activity = _activityController.text.trim();
    final diagnostic = _diagnosticController.text.trim();
    if (activity.isEmpty) {
      setState(() {
        _bannerMessage =
            'Enter an activity description before adding a work log.';
        _bannerIsError = true;
      });
      return;
    }

    setState(() {
      _submittingLog = true;
      _bannerMessage = null;
    });

    try {
      final created = await widget.repository.addWorkLog(
        token: widget.session.token,
        serviceOrderId: widget.serviceOrderId,
        activityDescription: activity,
        diagnosticResult: diagnostic.isEmpty ? null : diagnostic,
        nowUtc: _nowUtc,
      );
      if (!_stillValidSession()) return;
      final current = _details;
      if (current != null) {
        setState(() {
          _details = TechnicianOrderWorkDetails(
            serviceOrderId: current.serviceOrderId,
            orderNumber: current.orderNumber,
            status: current.status,
            plateNumber: current.plateNumber,
            vehicleName: current.vehicleName,
            reportedProblem: current.reportedProblem,
            estimatedCompletionLabel: current.estimatedCompletionLabel,
            canEditWork: current.canEditWork,
            items: current.items,
            workLogs: [created, ...current.workLogs],
          );
          _activityController.clear();
          _diagnosticController.clear();
          _submittingLog = false;
          _bannerMessage = 'Work log recorded.';
          _bannerIsError = false;
        });
      }
    } on ApiException catch (e) {
      if (!_stillValidSession()) return;
      setState(() {
        _submittingLog = false;
        _bannerMessage = e.message;
        _bannerIsError = true;
      });
    } catch (_) {
      if (!_stillValidSession()) return;
      setState(() {
        _submittingLog = false;
        _bannerMessage = 'Unable to save work log.';
        _bannerIsError = true;
      });
    }
  }

  Future<void> _requestSelectedPart() async {
    final part = _selectedPart;
    if (part == null || _locked || !_stillValidSession()) return;
    final qty = int.tryParse(_partQtyController.text.trim());
    if (qty == null || qty <= 0) {
      setState(() {
        _bannerMessage = 'Enter a valid positive part quantity.';
        _bannerIsError = true;
      });
      return;
    }
    setState(() {
      _partBusy = true;
      _bannerMessage = null;
    });
    try {
      final res = await widget.repository.requestPartForOrder(
        token: widget.session.token,
        serviceOrderId: widget.serviceOrderId,
        partId: part.partId,
        quantityRequested: qty,
      );
      if (!_stillValidSession()) return;
      setState(() {
        _partBusy = false;
        _partQtyController.text = '1';
        _bannerMessage = res.orderStatus == JobStatus.waitingForParts
            ? 'Requested ${part.name} (out of stock). Order paused: Waiting for Parts.'
            : 'Requested ${part.name} (Available).';
        _bannerIsError = false;
      });
      await _loadWork(keepBanner: true);
    } on ApiException catch (e) {
      if (!_stillValidSession()) return;
      setState(() {
        _partBusy = false;
        _bannerMessage = e.message;
        _bannerIsError = true;
      });
    } catch (_) {
      if (!_stillValidSession()) return;
      setState(() {
        _partBusy = false;
        _bannerMessage = 'Unable to request part.';
        _bannerIsError = true;
      });
    }
  }

  Future<void> _issuePart(OrderPartUsage pu) async {
    if (_locked || !_stillValidSession()) return;
    setState(() {
      _partBusy = true;
      _bannerMessage = null;
    });
    try {
      await widget.repository.issuePartRequest(
        token: widget.session.token,
        serviceOrderId: widget.serviceOrderId,
        partUsageId: pu.partUsageId,
        quantityToUse: pu.quantityRequested,
      );
      if (!_stillValidSession()) return;
      setState(() {
        _partBusy = false;
        _bannerMessage = 'Issued ${pu.quantityRequested} × ${pu.partName}.';
        _bannerIsError = false;
      });
      await _loadWork(keepBanner: true);
    } on ApiException catch (e) {
      if (!_stillValidSession()) return;
      setState(() {
        _partBusy = false;
        _bannerMessage = e.message;
        _bannerIsError = true;
      });
    } catch (_) {
      if (!_stillValidSession()) return;
      setState(() {
        _partBusy = false;
        _bannerMessage = 'Unable to issue part.';
        _bannerIsError = true;
      });
    }
  }

  Future<void> _markPartUnavailable(OrderPartUsage pu) async {
    if (_locked || !_stillValidSession()) return;
    setState(() {
      _partBusy = true;
      _bannerMessage = null;
    });
    try {
      await widget.repository.markPartUnavailableAndPause(
        token: widget.session.token,
        serviceOrderId: widget.serviceOrderId,
        partUsageId: pu.partUsageId,
      );
      if (!_stillValidSession()) return;
      setState(() {
        _partBusy = false;
        _bannerMessage =
            'Marked ${pu.partName} unavailable. Order paused (Waiting for Parts).';
        _bannerIsError = false;
      });
      await _loadWork(keepBanner: true);
    } on ApiException catch (e) {
      if (!_stillValidSession()) return;
      setState(() {
        _partBusy = false;
        _bannerMessage = e.message;
        _bannerIsError = true;
      });
    } catch (_) {
      if (!_stillValidSession()) return;
      setState(() {
        _partBusy = false;
        _bannerMessage = 'Unable to mark part unavailable.';
        _bannerIsError = true;
      });
    }
  }

  Future<void> _cancelPart(OrderPartUsage pu) async {
    if (_locked || !_stillValidSession()) return;
    setState(() {
      _partBusy = true;
      _bannerMessage = null;
    });
    try {
      await widget.repository.cancelPartRequest(
        token: widget.session.token,
        serviceOrderId: widget.serviceOrderId,
        partUsageId: pu.partUsageId,
      );
      if (!_stillValidSession()) return;
      setState(() {
        _partBusy = false;
        _bannerMessage = 'Cancelled part request for ${pu.partName}.';
        _bannerIsError = false;
      });
      await _loadWork(keepBanner: true);
    } on ApiException catch (e) {
      if (!_stillValidSession()) return;
      setState(() {
        _partBusy = false;
        _bannerMessage = e.message;
        _bannerIsError = true;
      });
    } catch (_) {
      if (!_stillValidSession()) return;
      setState(() {
        _partBusy = false;
        _bannerMessage = 'Unable to cancel part request.';
        _bannerIsError = true;
      });
    }
  }

  Future<void> _resumeOrder() async {
    if (_locked || !_stillValidSession()) return;
    setState(() {
      _partBusy = true;
      _bannerMessage = null;
    });
    try {
      await widget.repository.resumeServiceOrder(
        token: widget.session.token,
        serviceOrderId: widget.serviceOrderId,
      );
      if (!_stillValidSession()) return;
      setState(() {
        _partBusy = false;
        _bannerMessage = 'Service order resumed (In Service).';
        _bannerIsError = false;
      });
      await _loadWork(keepBanner: true);
    } on ApiException catch (e) {
      if (!_stillValidSession()) return;
      setState(() {
        _partBusy = false;
        _bannerMessage = e.message;
        _bannerIsError = true;
      });
    } catch (_) {
      if (!_stillValidSession()) return;
      setState(() {
        _partBusy = false;
        _bannerMessage = 'Unable to resume service order.';
        _bannerIsError = true;
      });
    }
  }

  Future<void> _completeOrder() async {
    if (_locked || !_stillValidSession()) return;
    setState(() {
      _completing = true;
      _bannerMessage = null;
    });
    try {
      await widget.repository.completeServiceOrder(
        token: widget.session.token,
        serviceOrderId: widget.serviceOrderId,
      );
      if (!_stillValidSession()) return;
      setState(() {
        _completing = false;
        _bannerMessage = 'Service order marked Completed.';
        _bannerIsError = false;
      });
      await _loadWork(keepBanner: true);
    } on ApiException catch (e) {
      if (!_stillValidSession()) return;
      setState(() {
        _completing = false;
        _bannerMessage = e.message;
        _bannerIsError = true;
      });
    } catch (_) {
      if (!_stillValidSession()) return;
      setState(() {
        _completing = false;
        _bannerMessage = 'Unable to complete service order.';
        _bannerIsError = true;
      });
    }
  }

  void _replaceItem(TechnicianChecklistItem updated) {
    final current = _details;
    if (current == null) return;
    setState(() {
      _details = TechnicianOrderWorkDetails(
        serviceOrderId: current.serviceOrderId,
        orderNumber: current.orderNumber,
        status: current.status,
        plateNumber: current.plateNumber,
        vehicleName: current.vehicleName,
        reportedProblem: current.reportedProblem,
        estimatedCompletionLabel: current.estimatedCompletionLabel,
        canEditWork: current.canEditWork,
        items: current.items
            .map((i) => i.itemId == updated.itemId ? updated : i)
            .toList(),
        workLogs: current.workLogs,
      );
    });
  }

  String _statusLabel(String raw) {
    switch (raw) {
      case 'PLANNED':
        return 'Planned';
      case 'IN_PROGRESS':
        return 'In Progress';
      case 'DONE':
        return 'Done';
      case 'CANCELLED':
        return 'Cancelled';
      default:
        return raw;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final details = _details;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Work • ${context.id(widget.orderNumber)}')),
        actions: [
          IconButton(
            key: const Key('tech_work_refresh_button'),
            tooltip: context.tr('Refresh'),
            onPressed: _loading || _writing ? null : _loadWork,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshSurface(
        refreshing: _hasData && _loading,
        error: _hasData ? _loadError : null,
        onRetry: () => _loadWork(),
        child: SingleChildScrollView(
          key: const Key('tech_work_scroll_view'),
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
              ? Container(
                  key: const Key('tech_work_error_card'),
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
                        context.tr('Could not load work details'),
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        context.errorText(_loadError!),
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 14),
                      FilledButton(
                        onPressed: _loadWork,
                        child: Text(context.tr('Try Again')),
                      ),
                    ],
                  ),
                )
              : details == null
              ? const SizedBox.shrink()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Order summary card (zero prices)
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
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 10,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              StatusBadge(status: details.status),
                              Text(
                                context.id(details.orderNumber),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: CustomerHomeAppearance.of(context)
                                      .accent,
                                  fontWeight: FontWeight.w700,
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
                              '${details.vehicleName} • ${context.id(details.plateNumber)}',
                            ),
                            style: theme.textTheme.titleMedium,
                          ),
                          if (details.reportedProblem.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              details.reportedProblem,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_bannerMessage != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        key: const Key('tech_work_banner'),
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
                    const SizedBox(height: 16),
                    Text(
                      context.tr('Service Checklist (${details.items.length})'),
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    if (details.items.isEmpty)
                      Container(
                        decoration: BoxDecoration(
                          color: CustomerHomeAppearance.of(context).surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: CustomerHomeAppearance.of(context).border,
                          ),
                        ),
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          context.tr(
                            'No service checklist items on this order.',
                          ),
                          style: theme.textTheme.bodySmall,
                        ),
                      )
                    else
                      ...details.items.map((item) {
                        final isBusy = _locked;
                        final isCancelled = item.workStatus == 'CANCELLED';
                        final nextStatus = _nextForwardStatus(item.workStatus);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Container(
                            key: Key('checklist_item_${item.itemId}'),
                            decoration: BoxDecoration(
                              color: CustomerHomeAppearance.of(context).surface,
                              borderRadius: BorderRadius.circular(14),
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
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      context.tr(item.serviceName),
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: CustomerHomeAppearance.of(
                                              context,
                                            ).accent,
                                          ),
                                    ),
                                    _ChecklistStatusChip(
                                      status: item.workStatus,
                                      label: _statusLabel(item.workStatus),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  context.tr(
                                    item.laborMinutes != null
                                        ? 'Qty ${item.quantity} • ${item.laborMinutes} min labor'
                                        : 'Qty ${item.quantity}',
                                  ),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                if (item.workNotes != null &&
                                    item.workNotes!.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    item.workNotes!,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                                if (details.status == JobStatus.inService &&
                                    details.canEditWork &&
                                    !isCancelled) ...[
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      if (nextStatus != null)
                                        FilledButton.tonal(
                                          key: Key(
                                            'checklist_advance_${item.itemId}',
                                          ),
                                          onPressed: isBusy
                                              ? null
                                              : () => _advanceItemStatus(item),
                                          child: Text(
                                            context.tr(
                                              _nextForwardLabel(
                                                item.workStatus,
                                              ),
                                            ),
                                          ),
                                        ),
                                      OutlinedButton(
                                        key: Key(
                                          'checklist_notes_${item.itemId}',
                                        ),
                                        onPressed: isBusy
                                            ? null
                                            : () => _openNotesLaborSheet(item),
                                        child: Text(
                                          context.tr('Notes / Labor'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      }),
                    // Spare Parts Section (Phase 3B FR-10 / FR-11)
                    const SizedBox(height: 16),
                    Text(
                      context.tr('Spare Parts (${_orderParts.length})'),
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    if (details.status == JobStatus.inService &&
                        _catalogParts.isNotEmpty) ...[
                      Container(
                        decoration: BoxDecoration(
                          color: CustomerHomeAppearance.of(context).surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: CustomerHomeAppearance.of(context).border,
                          ),
                        ),
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            DropdownButtonFormField<SparePartOption>(
                              key: const Key('tech_part_dropdown'),
                              initialValue: _selectedPart,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: context.tr('Spare Part'),
                                border: OutlineInputBorder(),
                              ),
                              items: _catalogParts
                                  .map(
                                    (p) => DropdownMenuItem(
                                      value: p,
                                      child: Text(
                                        context.tr(
                                          '${p.name} (Stock: ${p.quantityInStock})',
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: _locked
                                  ? null
                                  : (v) => setState(() => _selectedPart = v),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    key: const Key('tech_part_qty_field'),
                                    enabled: !_locked,
                                    controller: _partQtyController,
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      labelText: context.tr('Qty'),
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  flex: 2,
                                  child: OutlinedButton.icon(
                                    key: const Key('tech_request_part_button'),
                                    onPressed: _locked
                                        ? null
                                        : _requestSelectedPart,
                                    icon: const Icon(
                                      Icons.add_shopping_cart_outlined,
                                      size: 18,
                                    ),
                                    label: Text(context.tr('Request Part')),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (_orderParts.isEmpty)
                      Text(
                        context.tr('No spare part requests on this order.'),
                        style: theme.textTheme.bodySmall,
                      )
                    else
                      ..._orderParts.map(
                        (pu) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Container(
                            key: Key('tech_part_card_${pu.partUsageId}'),
                            decoration: BoxDecoration(
                              color: CustomerHomeAppearance.of(context).surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: CustomerHomeAppearance.of(context)
                                    .border,
                              ),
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
                                    '${pu.status} • Qty ${pu.quantityRequested} (Used ${pu.quantityUsed}) • Stock: ${pu.currentStock}',
                                  ),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                if (details.status != JobStatus.completed &&
                                    pu.quantityUsed == 0 &&
                                    pu.status != 'USED' &&
                                    pu.status != 'CANCELLED') ...[
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      if (details.status ==
                                              JobStatus.inService &&
                                          (pu.status == 'AVAILABLE' ||
                                              pu.status == 'REQUESTED'))
                                        FilledButton.tonal(
                                          key: Key(
                                            'tech_issue_part_${pu.partUsageId}',
                                          ),
                                          onPressed: _locked
                                              ? null
                                              : () => _issuePart(pu),
                                          child: Text(
                                            context.tr(
                                              'Issue Full (${pu.quantityRequested})',
                                            ),
                                          ),
                                        ),
                                      if (details.status ==
                                              JobStatus.inService &&
                                          (pu.status == 'AVAILABLE' ||
                                              pu.status == 'REQUESTED'))
                                        OutlinedButton(
                                          key: Key(
                                            'tech_pause_part_${pu.partUsageId}',
                                          ),
                                          onPressed: _locked
                                              ? null
                                              : () => _markPartUnavailable(pu),
                                          child: Text(
                                            context.tr('Mark Unavailable'),
                                          ),
                                        ),
                                      OutlinedButton(
                                        key: Key(
                                          'tech_cancel_part_${pu.partUsageId}',
                                        ),
                                        onPressed: _locked
                                            ? null
                                            : () => _cancelPart(pu),
                                        child: Text(context.tr('Cancel')),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (details.status == JobStatus.waitingForParts) ...[
                      const SizedBox(height: 10),
                      FilledButton(
                        key: const Key('tech_resume_order_button'),
                        onPressed:
                            _locked ||
                                _orderParts.any(
                                  (p) =>
                                      p.status == 'UNAVAILABLE' ||
                                      p.status == 'REQUESTED',
                                )
                            ? null
                            : _resumeOrder,
                        child: Text(context.tr('Resume Service')),
                      ),
                    ],
                    if (details.status == JobStatus.inService) ...[
                      const SizedBox(height: 14),
                      Builder(
                        builder: (_) {
                          final activeItems = details.items
                              .where((i) => i.workStatus != 'CANCELLED')
                              .toList();
                          final checklistReady =
                              activeItems.isNotEmpty &&
                              activeItems.every((i) => i.workStatus == 'DONE');
                          final partsReady = !_orderParts.any(
                            (p) =>
                                p.status == 'REQUESTED' ||
                                p.status == 'AVAILABLE' ||
                                p.status == 'UNAVAILABLE',
                          );
                          final canComplete = checklistReady && partsReady;
                          return DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: canComplete
                                  ? CustomerHomeAppearance.of(context)
                                        .ctaGradient
                                  : null,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: FilledButton(
                              key: const Key('tech_complete_order_button'),
                              style: canComplete
                                  ? FilledButton.styleFrom(
                                      backgroundColor: Colors.transparent,
                                      shadowColor: Colors.transparent,
                                      surfaceTintColor: Colors.transparent,
                                    )
                                  : null,
                              onPressed: _locked || !canComplete
                                  ? null
                                  : _completeOrder,
                              child: _completing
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
                                        canComplete ? 'Complete Service' : 'Complete Service (Finish Checklist & Parts)',
                                      ),
                                    ),
                            ),
                          );
                        },
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      context.tr(
                        'Order Work Logs (${details.workLogs.length})',
                      ),
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    if (details.status == JobStatus.inService &&
                        details.canEditWork) ...[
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
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              key: const Key('work_log_activity_field'),
                              enabled: !_locked,
                              controller: _activityController,
                              maxLines: 2,
                              decoration: InputDecoration(
                                labelText: context.tr('Activity Description *'),
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              key: const Key('work_log_diagnostic_field'),
                              enabled: !_locked,
                              controller: _diagnosticController,
                              maxLines: 2,
                              decoration: InputDecoration(
                                labelText: context.tr(
                                  'Diagnostic Result (Optional)',
                                ),
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 12),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: CustomerHomeAppearance.of(context)
                                    .ctaGradient,
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: CustomerHomeAppearance.of(context)
                                    .ctaShadows,
                              ),
                              child: FilledButton(
                                key: const Key('add_work_log_button'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.transparent,
                                  shadowColor: Colors.transparent,
                                  surfaceTintColor: Colors.transparent,
                                ),
                                onPressed: _locked ? null : _submitWorkLog,
                                child: _submittingLog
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
                                    : Text(context.tr('Add Work Log')),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (details.workLogs.isEmpty)
                      Text(
                        context.tr('No work logs recorded yet.'),
                        style: theme.textTheme.bodySmall,
                      )
                    else
                      ...details.workLogs.map(
                        (log) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Container(
                            key: Key('work_log_${log.workLogId}'),
                            decoration: BoxDecoration(
                              color: CustomerHomeAppearance.of(context).surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: CustomerHomeAppearance.of(context)
                                    .border,
                              ),
                            ),
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  log.activityDescription,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (log.diagnosticResult != null &&
                                    log.diagnosticResult!.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    context.tr(
                                      'Diagnostic: ${log.diagnosticResult!}',
                                    ),
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                                const SizedBox(height: 6),
                                Text(
                                  context.tr(
                                    log.createdAtLabel != null
                                        ? '${log.technicianName} • ${log.createdAtLabel}'
                                        : log.technicianName,
                                  ),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 12,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _NotesLaborSheet extends StatefulWidget {
  const _NotesLaborSheet({
    required this.serviceName,
    required this.statusLabel,
    required this.initialLabor,
    required this.initialNotes,
  });

  final String serviceName;
  final String statusLabel;
  final String initialLabor;
  final String initialNotes;

  @override
  State<_NotesLaborSheet> createState() => _NotesLaborSheetState();
}

class _NotesLaborSheetState extends State<_NotesLaborSheet> {
  late final TextEditingController _laborController;
  late final TextEditingController _notesController;

  @override
  void initState() {
    super.initState();
    _laborController = TextEditingController(text: widget.initialLabor);
    _notesController = TextEditingController(text: widget.initialNotes);
  }

  @override
  void dispose() {
    _laborController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 24 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.tr(widget.serviceName),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                context.tr('Current status: ${widget.statusLabel} (preserved)'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('item_labor_minutes_field'),
                controller: _laborController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: context.tr('Labor Minutes (Optional)'),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('item_work_notes_field'),
                controller: _notesController,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: context.tr('Internal Work Notes (Optional)'),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('save_item_notes_button'),
                onPressed: () => Navigator.of(context).pop((
                  labor: _laborController.text,
                  notes: _notesController.text,
                )),
                child: Text(context.tr('Save Notes & Labor')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChecklistStatusChip extends StatelessWidget {
  const _ChecklistStatusChip({required this.status, required this.label});

  final String status;
  final String label;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    switch (status) {
      case 'DONE':
        bg = CustomerHomeAppearance.of(context).emeraldBg;
        fg = CustomerHomeAppearance.of(context).emeraldFg;
        break;
      case 'IN_PROGRESS':
        bg = CustomerHomeAppearance.of(context).electricBlue
            .withValues(alpha: 0.14);
        fg = CustomerHomeAppearance.of(context).accent;
        break;
      case 'CANCELLED':
        bg = CustomerHomeAppearance.of(context).errorSurface;
        fg = CustomerHomeAppearance.of(context).error;
        break;
      default:
        bg = CustomerHomeAppearance.of(context).inset;
        fg = CustomerHomeAppearance.of(context).accent;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        context.tr(label),
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: fg, fontWeight: FontWeight.w700, fontSize: 12),
      ),
    );
  }
}

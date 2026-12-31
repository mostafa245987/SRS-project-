import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/drivecare_api.dart';
import '../../api/models.dart';
import '../../app_state.dart';
import '../../data/demo_staff.dart';
import '../../i18n.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui.dart';
import 'tech_diagnostics_screen.dart';
import 'tech_jobs_screen.dart';

/// FR-09: technician work detail, checklist and work logs.
class TechJobDetailScreen extends StatefulWidget {
  const TechJobDetailScreen({
    super.key,
    required this.serviceOrderId,
    this.orderNumber,
  });

  final int serviceOrderId;
  final String? orderNumber;

  @override
  State<TechJobDetailScreen> createState() => _TechJobDetailScreenState();
}

class _TechJobDetailScreenState extends State<TechJobDetailScreen> {
  bool _loaded = false;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  TechnicianOrderWork? _work;
  List<OrderPart> _parts = const [];
  List<SparePart> _catalog = const [];
  late final TextEditingController _activity;
  late final TextEditingController _diagnostic;

  @override
  void initState() {
    super.initState();
    _activity = TextEditingController();
    _diagnostic = TextEditingController();
  }

  @override
  void dispose() {
    _activity.dispose();
    _diagnostic.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    _load();
  }

  Future<void> _load() async {
    final state = AppScope.of(context);
    final session = state.sessionGeneration;
    final request = state.requestGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final work = state.isDemo
          ? DemoStaffData.technicianWork(widget.serviceOrderId)
          : await state.api.fetchTechnicianWork(widget.serviceOrderId);
      var parts = DemoStaffData.orderParts;
      var catalog = DemoStaffData.parts;
      if (!state.isDemo) {
        try {
          parts = await state.api.orderParts(widget.serviceOrderId);
          catalog = await state.api.partsCatalog();
        } catch (_) {
          // The work card still loads without the parts card.
        }
      }
      if (!mounted ||
          session != state.sessionGeneration ||
          request != state.requestGeneration) {
        return;
      }
      setState(() {
        _work = work;
        _parts = parts;
        _catalog = catalog;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(
        () => _error = error.statusCode == 403
            ? tr(context, 'notAssigned')
            : error.message,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = tr(context, 'dataLoadFailed'));
    } finally {
      if (mounted &&
          session == state.sessionGeneration &&
          request == state.requestGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _start() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr(context, 'startJobConfirm')),
        content: Text(tr(context, 'startJob')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(tr(context, 'cancel')),
          ),
          TextButton(
            key: const Key('confirm_start_job'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(tr(context, 'startJob')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final state = AppScope.of(context);
    if (state.isDemo) {
      showAppSnack(context, tr(context, 'jobUpdated'));
      return;
    }
    setState(() => _busy = true);
    try {
      await state.api.startTechnicianOrder(widget.serviceOrderId);
      if (!mounted) return;
      showAppSnack(context, tr(context, 'jobUpdated'));
      await _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _complete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr(context, 'completeConfirm')),
        content: Text(tr(context, 'workChecklist')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(tr(context, 'cancel')),
          ),
          TextButton(
            key: const Key('confirm_complete_job'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(tr(context, 'completeJob')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final state = AppScope.of(context);
    if (state.isDemo) {
      showAppSnack(context, tr(context, 'jobUpdated'));
      return;
    }
    setState(() => _busy = true);
    try {
      await state.api.completeServiceOrder(widget.serviceOrderId);
      if (!mounted) return;
      showAppSnack(context, tr(context, 'jobUpdated'));
      await _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resume() async {
    final state = AppScope.of(context);
    if (state.isDemo) {
      showAppSnack(context, tr(context, 'jobUpdated'));
      return;
    }
    setState(() => _busy = true);
    try {
      await state.api.resumeServiceOrder(widget.serviceOrderId);
      if (!mounted) return;
      showAppSnack(context, tr(context, 'jobUpdated'));
      await _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _advance(WorkItem item) async {
    final next = switch (item.workStatus) {
      'PLANNED' => 'IN_PROGRESS',
      'IN_PROGRESS' => 'DONE',
      _ => null,
    };
    if (next == null) return;
    final state = AppScope.of(context);
    if (state.isDemo) {
      showAppSnack(context, tr(context, 'jobUpdated'));
      return;
    }
    setState(() => _busy = true);
    try {
      await state.api.updateWorkItem(
        serviceOrderId: widget.serviceOrderId,
        itemId: item.itemId,
        workStatus: next,
      );
      if (!mounted) return;
      await _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveLog() async {
    final activity = _activity.text.trim();
    if (activity.isEmpty) {
      showAppSnack(
        context,
        tr(context, 'logRequired'),
        icon: Icons.info_outline_rounded,
      );
      return;
    }
    final state = AppScope.of(context);
    if (state.isDemo) {
      _activity.clear();
      _diagnostic.clear();
      showAppSnack(context, tr(context, 'savedMessage'));
      return;
    }
    setState(() => _busy = true);
    try {
      await state.api.addWorkLog(
        serviceOrderId: widget.serviceOrderId,
        activityDescription: activity,
        diagnosticResult: _diagnostic.text,
      );
      if (!mounted) return;
      _activity.clear();
      _diagnostic.clear();
      showAppSnack(context, tr(context, 'savedMessage'));
      await _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestPart() async {
    final work = _work;
    if (work == null) return;
    if (work.status != JobStatus.inService) {
      showAppSnack(
        context,
        tr(context, 'requestPartNeedsInService'),
        icon: Icons.info_outline_rounded,
      );
      return;
    }
    final state = AppScope.of(context);
    if (state.isDemo) {
      showAppSnack(
        context,
        tr(context, 'demoNeedsServer'),
        icon: Icons.info_outline_rounded,
      );
      return;
    }
    if (_catalog.isEmpty) {
      showAppSnack(
        context,
        tr(context, 'partsEmpty'),
        icon: Icons.info_outline_rounded,
      );
      return;
    }
    final ask = await showModalBottomSheet<_PartAsk>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _RequestPartSheet(catalog: _catalog),
    );
    if (!mounted || ask == null) return;
    setState(() => _busy = true);
    try {
      await state.api.requestPart(
        serviceOrderId: widget.serviceOrderId,
        partId: ask.partId,
        quantity: ask.quantity,
        notes: ask.notes,
      );
      if (!mounted) return;
      showAppSnack(
        context,
        tr(context, 'partRequested'),
        icon: Icons.check_circle_outline_rounded,
      );
      await _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openDiagnostics() async {
    final work = _work;
    if (work == null) return;
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => TechnicianDiagnosticsScreen(
          serviceOrderId: work.serviceOrderId,
          returnTextToCaller: true,
        ),
      ),
    );
    if (!mounted || result == null) return;
    // Non-destructive: this only fills the editable draft. Nothing is saved.
    _diagnostic.text = result;
    showAppSnack(context, tr(context, 'copiedDraft'));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final work = _work;
    final active =
        work != null &&
        (work.status == JobStatus.inService ||
            work.status == JobStatus.waitingForParts);
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            PageHeader(
              title: tr(context, 'currentJob'),
              subtitle: work?.orderNumber ?? widget.orderNumber,
            ),
            const SizedBox(height: 16),
            if (_loading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.only(top: 40),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_error != null)
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_error!, style: context.text.bodyMedium),
                    const SizedBox(height: 8),
                    TextButton(onPressed: _load, child: Text(tr(context, 'retry'))),
                  ],
                ),
              )
            else if (work != null) ...[
              AppCard(
                goldBorder: true,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            work.vehicleName,
                            style: context.text.titleLarge,
                          ),
                        ),
                        StatusBadge(
                          label: tr(context, techStatusKey(work.status)),
                          tone: techStatusTone(work.status),
                          dot: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      work.plateNumber,
                      textDirection: TextDirection.ltr,
                      style: context.text.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      work.reportedProblem,
                      style: context.text.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (work.status == JobStatus.pending)
                AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(context, 'startNeedsApproval'),
                        style: context.text.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      GoldButton(
                        label: tr(context, 'startJob'),
                        icon: Icons.play_arrow_rounded,
                        height: 44,
                        busy: _busy,
                        onTap: _start,
                      ),
                    ],
                  ),
                ),
              if (work.status == JobStatus.inService)
                GoldButton(
                  key: const Key('complete_job'),
                  label: tr(context, 'completeJob'),
                  icon: Icons.task_alt_rounded,
                  height: 44,
                  busy: _busy,
                  onTap: _complete,
                ),
              if (work.status == JobStatus.waitingForParts)
                GoldButton(
                  key: const Key('resume_job'),
                  label: tr(context, 'resumeService'),
                  icon: Icons.play_arrow_rounded,
                  height: 44,
                  busy: _busy,
                  onTap: _resume,
                ),
              const SizedBox(height: 16),
              SectionHeader(title: tr(context, 'partsOnOrder')),
              const SizedBox(height: 8),
              AppCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_parts.isEmpty)
                      Text(
                        tr(context, 'noPartsOnOrder'),
                        style: context.text.bodySmall,
                      )
                    else
                      for (final part in _parts) ...[
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    part.partName,
                                    style: context.text.titleSmall,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${part.partNumber} · ${part.quantityRequested} ${tr(context, 'unitsLabel')}',
                                    textDirection: TextDirection.ltr,
                                    style: context.text.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            StatusBadge(
                              label: part.status.replaceAll('_', ' '),
                              tone: part.isWaiting
                                  ? BadgeTone.gold
                                  : BadgeTone.positive,
                            ),
                          ],
                        ),
                        if (part != _parts.last)
                          Divider(color: c.border, height: 16),
                      ],
                    const SizedBox(height: 10),
                    SoftButton(
                      key: const Key('request_part'),
                      label: tr(context, 'requestPartAction'),
                      icon: Icons.inventory_2_outlined,
                      height: 40,
                      onTap: _busy ? null : _requestPart,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SectionHeader(title: tr(context, 'workChecklist')),
              const SizedBox(height: 8),
              AppCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    for (final item in work.items) ...[
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.serviceName, style: context.text.titleMedium),
                                const SizedBox(height: 2),
                                Text(
                                  item.workNotes ?? '—',
                                  style: context.text.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          StatusBadge(
                            label: item.workStatus.replaceAll('_', ' '),
                            tone: item.workStatus == 'DONE'
                                ? BadgeTone.positive
                                : item.workStatus == 'IN_PROGRESS'
                                ? BadgeTone.gold
                                : BadgeTone.neutral,
                          ),
                          if (work.canEditWork && item.workStatus != 'DONE')
                            IconButton(
                              key: Key('advance_item_${item.itemId}'),
                              onPressed: _busy ? null : () => _advance(item),
                              icon: Icon(
                                Icons.arrow_forward_rounded,
                                size: 18,
                                color: c.gold,
                              ),
                            ),
                        ],
                      ),
                      if (item != work.items.last)
                        Divider(color: c.border, height: 22),
                    ],
                    if (work.items.isEmpty)
                      Text(
                        tr(context, 'noItems'),
                        style: context.text.bodySmall,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SectionHeader(title: tr(context, 'addWorkLog')),
              const SizedBox(height: 8),
              AppCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    TextField(
                      key: const Key('work_activity'),
                      controller: _activity,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: tr(context, 'activityLabel'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      key: const Key('work_diagnostic'),
                      controller: _diagnostic,
                      maxLines: 3,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        hintText: tr(context, 'diagnosticResult'),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        tr(context, 'draftEditable'),
                        style: context.text.bodySmall,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SoftButton(
                      label: tr(context, 'saveLog'),
                      icon: Icons.save_outlined,
                      height: 42,
                      onTap: _busy ? null : _saveLog,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (active)
                AppCard(
                  padding: const EdgeInsets.all(14),
                  onTap: _openDiagnostics,
                  child: Row(
                    children: [
                      IconTile(icon: Icons.memory_rounded, size: 38),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr(context, 'sensorFindingShort'),
                              style: context.text.titleMedium,
                            ),
                            Text(
                              tr(context, 'aiNotConfirmed'),
                              maxLines: 2,
                              style: context.text.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: c.gold),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              SectionHeader(title: tr(context, 'workLogs')),
              const SizedBox(height: 8),
              for (final log in work.logs) ...[
                AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        log.activityDescription,
                        style: context.text.titleSmall,
                      ),
                      if (log.diagnosticResult != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          log.diagnosticResult!,
                          textDirection: TextDirection.ltr,
                          style: context.text.bodySmall,
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        log.technicianName ?? '',
                        style: context.text.labelSmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
              if (work.logs.isEmpty)
                AppCard(
                  child: Text(tr(context, 'noItems'), style: context.text.bodySmall),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PartAsk {
  const _PartAsk({required this.partId, required this.quantity, this.notes});

  final int partId;
  final int quantity;
  final String? notes;
}

class _RequestPartSheet extends StatefulWidget {
  const _RequestPartSheet({required this.catalog});

  final List<SparePart> catalog;

  @override
  State<_RequestPartSheet> createState() => _RequestPartSheetState();
}

class _RequestPartSheetState extends State<_RequestPartSheet> {
  int? _partId;
  final _quantity = TextEditingController(text: '1');
  final _notes = TextEditingController();

  @override
  void dispose() {
    _quantity.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _submit() {
    final partId = _partId;
    final quantity = int.tryParse(_quantity.text.trim());
    if (partId == null || quantity == null || quantity <= 0) {
      showAppSnack(
        context,
        tr(context, 'checkFields'),
        icon: Icons.info_outline_rounded,
      );
      return;
    }
    Navigator.of(context).pop(
      _PartAsk(
        partId: partId,
        quantity: quantity,
        notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr(context, 'requestPartTitle'), style: context.text.titleLarge),
          const SizedBox(height: 12),
          DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              key: const Key('part_picker'),
              isExpanded: true,
              value: _partId,
              dropdownColor: c.surface,
              hint: Text(tr(context, 'partLabel')),
              items: [
                for (final part in widget.catalog)
                  DropdownMenuItem(
                    value: part.partId,
                    child: Text(
                      '${part.name} · ${part.partNumber}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodyMedium,
                    ),
                  ),
              ],
              onChanged: (value) => setState(() => _partId = value),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('part_quantity'),
            controller: _quantity,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(hintText: tr(context, 'quantityLabel')),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _notes,
            maxLines: 2,
            decoration: InputDecoration(
              hintText: tr(context, 'partNotesLabel'),
            ),
          ),
          const SizedBox(height: 14),
          GoldButton(
            key: const Key('confirm_request_part'),
            label: tr(context, 'requestPartAction'),
            icon: Icons.send_rounded,
            height: 44,
            onTap: _submit,
          ),
        ],
      ),
    );
  }
}

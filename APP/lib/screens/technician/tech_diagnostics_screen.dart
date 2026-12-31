import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/drivecare_api.dart';
import '../../api/models.dart';
import '../../app_state.dart';
import '../../data/demo_staff.dart';
import '../../i18n.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../../widgets/workspace_header.dart';

/// AI sensor diagnostics. Output is always shown as a sensor-based finding,
/// never a confirmed fault, and nothing is written to the database.
class TechnicianDiagnosticsScreen extends StatefulWidget {
  const TechnicianDiagnosticsScreen({
    super.key,
    this.serviceOrderId,
    this.returnTextToCaller = false,
  });

  final int? serviceOrderId;
  final bool returnTextToCaller;

  @override
  State<TechnicianDiagnosticsScreen> createState() =>
      _TechnicianDiagnosticsScreenState();
}

class _DiagnosticInput {
  const _DiagnosticInput(
    this.name,
    this.unit,
    this.min,
    this.max,
    this.value,
  );
  final String name;
  final String unit;
  final double? min;
  final double? max;
  final double value;
}

class _TechnicianDiagnosticsScreenState
    extends State<TechnicianDiagnosticsScreen> {
  static const _demoInputs = [
    _DiagnosticInput('Engine speed', 'rpm', 0, 9000, 1800),
    _DiagnosticInput('Coolant temp', '°C', -60, 300, 92),
    _DiagnosticInput('Intake air temp', '°C', -60, 300, 34),
    _DiagnosticInput('Battery voltage', 'V', 0, 30, 13.8),
    _DiagnosticInput('Throttle position', '%', 0, 100, 14),
  ];

  bool _loaded = false;
  bool _loading = true;
  bool _running = false;
  bool _modelUnavailable = false;
  String? _error;
  List<TechOrder> _activeOrders = const [];
  int? _selectedOrderId;
  String _kind = 'engine';
  List<_DiagnosticInput> _inputs = const [];
  final Map<String, TextEditingController> _controllers = {};
  final ScrollController _scroll = ScrollController();
  DiagnosticPrediction? _prediction;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    _load();
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  /// The result card sits under the long readings form. Scroll to it so the
  /// technician sees the scan answer without hunting for it.
  void _revealResult() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    });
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
      final orders = state.isDemo
          ? DemoStaffData.techOrders.where((order) => order.isActive).toList()
          : (await state.api.fetchTechnicianOrders())
                .where((order) => order.isActive)
                .toList();
      if (!mounted ||
          session != state.sessionGeneration ||
          request != state.requestGeneration) {
        return;
      }
      final selected =
          widget.serviceOrderId ??
          (orders.isEmpty ? null : orders.first.serviceOrderId);
      setState(() {
        _activeOrders = orders;
        _selectedOrderId = selected;
        _inputs = _demoInputs;
        _buildControllers();
      });
      if (!state.isDemo && selected != null) {
        await _loadForm();
      }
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

  void _buildControllers() {
    for (final input in _inputs) {
      _controllers[input.name] = TextEditingController(
        text: input.value.toString(),
      );
    }
  }

  Future<void> _loadForm() async {
    final state = AppScope.of(context);
    final session = state.sessionGeneration;
    final request = state.requestGeneration;
    try {
      final form = await state.api.diagnosticsForm(_kind);
      final rawFields = form['fields'];
      final fixtures = form['fixtures'];
      final preset = fixtures is List && fixtures.isNotEmpty
          ? ((fixtures.first as Map)['readings'] as Map)
          : const {};
      if (!mounted ||
          session != state.sessionGeneration ||
          request != state.requestGeneration) {
        return;
      }
      if (rawFields is! List || rawFields.isEmpty) {
        setState(() => _modelUnavailable = true);
        return;
      }
      for (final controller in _controllers.values) {
        controller.dispose();
      }
      _controllers.clear();
      final inputs = <_DiagnosticInput>[];
      for (final field in rawFields.whereType<Map>()) {
        final name = '${field['name']}';
        final value = preset[name];
        inputs.add(
          _DiagnosticInput(
            name,
            '${field['unit'] ?? ''}',
            (field['min'] as num?)?.toDouble(),
            (field['max'] as num?)?.toDouble(),
            value is num ? value.toDouble() : 0,
          ),
        );
      }
      setState(() {
        _inputs = inputs;
        _modelUnavailable = false;
        _prediction = null;
        _buildControllers();
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _modelUnavailable = true;
        _error = error.statusCode == 503
            ? tr(context, 'scanUnavailable')
            : error.message;
      });
    }
  }

  Future<void> _run() async {
    final state = AppScope.of(context);
    final readings = <String, double>{};
    for (final input in _inputs) {
      final raw = _controllers[input.name]?.text.trim() ?? '';
      final value = double.tryParse(raw);
      if (value == null ||
          (input.min != null && value < input.min!) ||
          (input.max != null && value > input.max!)) {
        showAppSnack(
          context,
          tr(context, 'sensorReadingsRequired'),
          icon: Icons.info_outline_rounded,
        );
        return;
      }
      readings[input.name] = value;
    }
    if (readings.isEmpty) {
      showAppSnack(
        context,
        tr(context, 'selectJobForScan'),
        icon: Icons.info_outline_rounded,
      );
      return;
    }

    setState(() {
      _running = true;
      _error = null;
      _prediction = null;
    });
    if (state.isDemo) {
      setState(() {
        _prediction = const DiagnosticPrediction(
          labels: ['Class 0', 'Class 1', 'Class 2', 'Class 3'],
          scores: [0.12, 0.61, 0.19, 0.08],
          readings: {},
          fictionalOnly: true,
          classId: 1,
          bestLabel: 'Class 1',
        );
        _running = false;
      });
      _revealResult();
      return;
    }

    final session = state.sessionGeneration;
    final request = state.requestGeneration;
    try {
      final result = await state.api.runDiagnostics(
        kind: _kind,
        readings: readings,
      );
      if (!mounted ||
          session != state.sessionGeneration ||
          request != state.requestGeneration) {
        return;
      }
      setState(() => _prediction = result);
      _revealResult();
    } on ApiException catch (error) {
      if (!mounted ||
          session != state.sessionGeneration ||
          request != state.requestGeneration) {
        return;
      }
      setState(() {
        _error = error.statusCode == 503
            ? tr(context, 'scanUnavailable')
            : error.message;
      });
      _revealResult();
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = tr(context, 'scanFailed'));
      _revealResult();
    } finally {
      if (mounted &&
          session == state.sessionGeneration &&
          request == state.requestGeneration) {
        setState(() => _running = false);
      }
    }
  }

  String _handoffText(DiagnosticPrediction prediction) {
    final lines = <String>[
      'Sensor-based finding (AI-assisted). Not a confirmed fault.',
      'Best match: ${prediction.bestLabel ?? prediction.labels.first}',
      for (var i = 0; i < prediction.labels.length; i++)
        '${prediction.labels[i]}: ${(prediction.scores[i] * 100).toStringAsFixed(1)}%',
      'Readings: ${prediction.readings.entries.map((entry) => '${entry.key}=${entry.value}').join(', ')}',
    ];
    return lines.join('\n');
  }

  void _copy() {
    final prediction = _prediction;
    if (prediction == null) return;
    final text = _handoffText(prediction);
    if (widget.returnTextToCaller) {
      Navigator.of(context).pop(text);
      return;
    }
    Clipboard.setData(ClipboardData(text: text));
    showAppSnack(context, tr(context, 'copiedDraft'));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final state = AppScope.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: ListView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          const WorkspaceHeader(
            icon: Icons.memory_rounded,
            title: 'AI Sensor Diagnostics',
            subtitle: 'Sensor-based finding (AI-assisted)',
            trailing: [LiveBadge()],
          ),
          const SizedBox(height: 14),
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 18, color: c.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr(context, 'sensorFinding'),
                    style: context.text.bodySmall,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_activeOrders.isEmpty)
            AppCard(
              child: Text(
                tr(context, 'diagnosticsActiveOnly'),
                style: context.text.bodyMedium,
              ),
            )
          else ...[
            SectionHeader(title: tr(context, 'scanOrderLabel')),
            const SizedBox(height: 8),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  key: const Key('scan_order'),
                  isExpanded: true,
                  value: _selectedOrderId,
                  dropdownColor: c.surface,
                  items: [
                    for (final order in _activeOrders)
                      DropdownMenuItem(
                        value: order.serviceOrderId,
                        child: Text(
                          '${order.orderNumber} · ${order.vehicleName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodyMedium,
                        ),
                      ),
                  ],
                  onChanged: (value) => setState(() {
                    _selectedOrderId = value;
                    _prediction = null;
                    _error = null;
                  }),
                ),
              ),
            ),
            const SizedBox(height: 12),
            PillTabs(
              labels: const ['Engine', 'OBD'],
              index: _kind == 'engine' ? 0 : 1,
              onChanged: (index) async {
                setState(() {
                  _kind = index == 0 ? 'engine' : 'obd';
                  _prediction = null;
                });
                if (!state.isDemo) await _loadForm();
              },
            ),
          ],
          const SizedBox(height: 14),
          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.only(top: 30),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_modelUnavailable)
            AppCard(
              key: const Key('scan_unavailable'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr(context, 'scanUnavailable'), style: context.text.titleSmall),
                  const SizedBox(height: 4),
                  Text(
                    tr(context, 'fictionalScanNote'),
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            )
          else if (_activeOrders.isNotEmpty) ...[
            SectionHeader(title: tr(context, 'readingsLabel')),
            const SizedBox(height: 8),
            AppCard(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  for (final input in _inputs) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${input.name}${input.unit.isEmpty ? '' : ' (${input.unit})'}',
                            style: context.text.bodySmall,
                          ),
                        ),
                        SizedBox(
                          width: 110,
                          child: TextField(
                            key: Key('reading_${input.name}'),
                            controller: _controllers[input.name],
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: true,
                            ),
                            textDirection: TextDirection.ltr,
                            textAlign: TextAlign.end,
                            style: context.text.bodyMedium,
                            decoration: const InputDecoration(
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 10,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  const SizedBox(height: 4),
                  GoldButton(
                    label: tr(context, 'runScan'),
                    icon: Icons.play_circle_outline_rounded,
                    height: 44,
                    busy: _running,
                    onTap: _run,
                  ),
                ],
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            AppCard(
              key: const Key('scan_error'),
              child: Text(_error!, style: context.text.bodyMedium),
            ),
          ],
          if (_prediction != null) ...[
            const SizedBox(height: 14),
            AppCard(
              key: const Key('scan_result'),
              goldBorder: true,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.sensors_rounded, size: 18, color: c.gold),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tr(context, 'sensorFinding'),
                          style: context.text.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  for (var i = 0; i < _prediction!.labels.length; i++) ...[
                    Row(
                      children: [
                        SizedBox(
                          width: 90,
                          child: Text(
                            _prediction!.labels[i],
                            textDirection: TextDirection.ltr,
                            style: context.text.bodySmall,
                          ),
                        ),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: _prediction!.scores[i].clamp(0, 1),
                              minHeight: 6,
                              backgroundColor: c.surfaceAlt,
                              color: i == _prediction!.classId ||
                                      _prediction!.labels[i] ==
                                          _prediction!.bestLabel
                                  ? c.gold
                                  : c.gold.withValues(alpha: 0.4),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${(_prediction!.scores[i] * 100).toStringAsFixed(1)}%',
                          style: context.text.labelSmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    tr(context, 'aiNotConfirmed'),
                    style: context.text.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  SoftButton(
                    key: const Key('copy_to_notes'),
                    label: tr(context, 'copyToNotes'),
                    icon: Icons.content_copy_rounded,
                    height: 42,
                    onTap: _copy,
                  ),
                ],
              ),
            ),
          ],
          ],
        ),
      ),
    );
  }
}

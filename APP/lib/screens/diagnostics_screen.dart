import 'dart:async';

import 'package:flutter/material.dart';

import '../api/drivecare_api.dart';
import '../api/models.dart';
import '../app_state.dart';
import '../data/drivecare_data.dart';
import '../i18n.dart';
import '../theme/app_theme.dart';
import '../widgets/gauges.dart';
import '../widgets/ui.dart';

class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({super.key});

  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> {
  bool _scanning = false;
  bool _scanned = false;
  DiagnosticPrediction? _prediction;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _runScan() async {
    if (_scanning) return;
    final state = AppScope.of(context);
    final technician = state.isLive && state.role == UserRole.technician;
    setState(() {
      _scanning = true;
      _scanned = false;
      _prediction = null;
    });
    _timer?.cancel();
    await Future<void>.delayed(const Duration(milliseconds: 3400));
    if (!mounted) return;

    if (technician) {
      try {
        final prediction = await state.api.runObdModelDemo();
        if (!mounted) return;
        setState(() => _prediction = prediction);
      } on ApiException catch (error) {
        if (!mounted) return;
        showAppSnack(
          context,
          error.message,
          icon: Icons.error_outline_rounded,
        );
      }
    }
    if (!mounted) return;
    setState(() {
      _scanning = false;
      _scanned = true;
    });
    showAppSnack(
      context,
      _prediction?.bestLabel ?? tr(context, 'allSystemsOk'),
    );
  }

  void _showDetails(DiagnosticSystem system) {
    final c = context.colors;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconTile(icon: system.icon),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    tr(context, system.titleKey),
                    style: context.text.titleLarge,
                  ),
                ),
                StatusBadge(
                  label: tr(context, system.passed ? 'passed' : 'worn'),
                  tone: system.passed ? BadgeTone.positive : BadgeTone.warning,
                  dot: true,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(tr(context, system.detailKey), style: context.text.bodyLarge),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: GoldButton(
                label: tr(context, 'done'),
                onTap: () => Navigator.of(context).pop(),
              ),
            ),
            const SizedBox(height: 4),
            Center(
              child: Text(
                tr(context, 'subsystemDetails'),
                style: TextStyle(
                  fontSize: 9.5,
                  color: c.textSecondary.withValues(alpha: 0.7),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          children: [
            PageHeader(
              title: tr(context, 'diagnosticsTitle'),
              subtitle: 'OBD2 · ${tr(context, 'liveData')}',
              actions: [
                StatusBadge(label: 'OBD2', tone: BadgeTone.positive, dot: true),
              ],
            ),
            const SizedBox(height: 16),
            AppCard(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          tr(context, 'obdConnected'),
                          style: context.text.titleMedium,
                        ),
                      ),
                      StatusBadge(
                        label: _scanning
                            ? tr(context, 'scanning')
                            : _scanned
                            ? tr(context, 'scanComplete')
                            : tr(context, 'normal'),
                        tone: _scanning
                            ? BadgeTone.warning
                            : _scanned
                            ? BadgeTone.positive
                            : BadgeTone.gold,
                        dot: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  RadarScan(
                    scanning: _scanning,
                    size: 196,
                    child: Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c.surface,
                        border: Border.all(
                          color: c.gold.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Icon(
                        Icons.directions_car_filled_rounded,
                        size: 30,
                        color: c.gold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _scanning
                        ? tr(context, 'scanningSystems')
                        : _scanned
                        ? tr(context, 'scanComplete')
                        : tr(context, 'allSystemsOk'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _scanned ? c.positive : c.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  GoldButton(
                    label: _scanning
                        ? tr(context, 'scanningSystems')
                        : tr(context, 'startFullScan'),
                    icon: _scanning ? null : Icons.radar_rounded,
                    busy: _scanning,
                    height: 46,
                    onTap: _runScan,
                  ),
                ],
              ),
            ),
            if (_prediction != null) ...[
              const SizedBox(height: 14),
              AppCard(
                goldBorder: true,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconTile(icon: Icons.psychology_rounded, size: 36),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            tr(context, 'modelDemo'),
                            style: context.text.titleMedium,
                          ),
                        ),
                        StatusBadge(
                          label: tr(context, 'detectedCodes'),
                          tone: BadgeTone.gold,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (var i = 0; i < _prediction!.labels.length; i++)
                      if (_prediction!.scores.length > i)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _prediction!.labels[i],
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: c.textPrimary,
                                  ),
                                ),
                              ),
                              Text(
                                '${(_prediction!.scores[i] * 100).toStringAsFixed(1)}%',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: c.gold,
                                ),
                              ),
                            ],
                          ),
                        ),
                    const SizedBox(height: 6),
                    Text(
                      tr(context, 'fictionalScan'),
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w500,
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_prediction == null &&
                AppScope.of(context).isLive &&
                AppScope.of(context).role == UserRole.technician) ...[
              const SizedBox(height: 10),
              Text(
                tr(context, 'noCodes'),
                style: context.text.bodySmall,
              ),
            ],
            const SizedBox(height: 18),
            SectionHeader(title: tr(context, 'subsystemDetails')),
            const SizedBox(height: 10),
            for (final system in DriveCareData.systems) ...[
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                onTap: () => _showDetails(system),
                child: Row(
                  children: [
                    IconTile(icon: system.icon, size: 38),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        tr(context, system.titleKey),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusBadge(
                      label: tr(context, system.passed ? 'passed' : 'worn'),
                      tone: system.passed
                          ? BadgeTone.positive
                          : BadgeTone.warning,
                      dot: true,
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Directionality.of(context) == TextDirection.rtl
                          ? Icons.chevron_left_rounded
                          : Icons.chevron_right_rounded,
                      size: 17,
                      color: c.textSecondary,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 9),
            ],
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: AppCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr(context, 'activeFaults'),
                          style: context.text.bodySmall,
                        ),
                        const SizedBox(height: 10),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '0',
                              style: TextStyle(
                                fontSize: 32,
                                height: 1,
                                fontWeight: FontWeight.w800,
                                color: c.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: StatusBadge(
                                label: tr(context, 'good'),
                                tone: BadgeTone.positive,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          tr(context, 'allSystemsOk'),
                          style: TextStyle(
                            fontSize: 9.5,
                            color: c.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 12,
                    ),
                    child: Column(
                      children: [
                        Text(
                          tr(context, 'engineTemp'),
                          style: context.text.bodySmall,
                        ),
                        ArcGauge(
                          value: 0.72,
                          label: '',
                          valueText: '195°F',
                          size: 96,
                        ),
                        Text(
                          tr(context, 'coolantOk'),
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w500,
                            color: c.positive,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

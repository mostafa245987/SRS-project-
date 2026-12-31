import 'package:flutter/material.dart';

import '../../api/models.dart';
import '../../app_state.dart';
import '../../i18n.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../order_details_screen.dart';

/// Staff-facing vehicle history from GET /vehicles/:vehicleId/history.
class StaffVehicleHistoryScreen extends StatefulWidget {
  const StaffVehicleHistoryScreen({
    super.key,
    required this.vehicleId,
    required this.title,
  });

  final int vehicleId;
  final String title;

  @override
  State<StaffVehicleHistoryScreen> createState() =>
      _StaffVehicleHistoryScreenState();
}

class _StaffVehicleHistoryScreenState extends State<StaffVehicleHistoryScreen> {
  bool _loaded = false;
  bool _loading = true;
  String? _error;
  List<HistoryVisit> _visits = const [];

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
      final visits = state.isDemo
          ? const <HistoryVisit>[
              HistoryVisit(
                orderNumber: 'SO-2026-0104',
                status: JobStatus.delivered,
                receivedAtIso: '2026-09-02T09:00:00.000Z',
                total: '1,850.00',
                services: ['Brake fluid flush'],
                odometerInKm: 43100,
                serviceOrderId: 104,
              ),
            ]
          : await state.api.vehicleHistory(widget.vehicleId);
      if (!mounted ||
          session != state.sessionGeneration ||
          request != state.requestGeneration) {
        return;
      }
      setState(() => _visits = visits);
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

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            PageHeader(
              title: tr(context, 'staffHistoryTitle'),
              subtitle: widget.title,
            ),
            const SizedBox(height: 16),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else if (_error != null)
              AppCard(
                child: Row(
                  children: [
                    Expanded(child: Text(_error!, style: context.text.bodyMedium)),
                    TextButton(onPressed: _load, child: Text(tr(context, 'retry'))),
                  ],
                ),
              )
            else if (_visits.isEmpty)
              AppCard(
                child: Text(tr(context, 'noItems'), style: context.text.bodyMedium),
              )
            else
              for (final visit in _visits) ...[
                AppCard(
                  padding: const EdgeInsets.all(14),
                  onTap: visit.serviceOrderId == null
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => OrderDetailsScreen(
                              orderId: visit.serviceOrderId!,
                            ),
                          ),
                        ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            visit.orderNumber,
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: c.gold,
                            ),
                          ),
                          const Spacer(),
                          StatusBadge(
                            label: visit.status.label,
                            tone: BadgeTone.positive,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        visit.services.join(', '),
                        style: context.text.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (visit.odometerInKm != null)
                            '${visit.odometerInKm} km',
                          if (visit.total.isNotEmpty)
                            '${tr(context, 'totalLabel')}: ${visit.total}',
                        ].join(' · '),
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
            if (_visits.isNotEmpty && AppScope.of(context).isDemo)
              Text(
                tr(context, 'demoNoNetwork'),
                style: context.text.bodySmall?.copyWith(color: c.warning),
              ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/vehicle_health.dart';
import '../i18n.dart';
import '../theme/app_theme.dart';
import '../widgets/gauges.dart';
import '../widgets/ui.dart';

/// Lets the car owner correct the three readings. The health score is
/// calculated from the values on save.
class VehicleHealthScreen extends StatefulWidget {
  const VehicleHealthScreen({super.key});

  @override
  State<VehicleHealthScreen> createState() => _VehicleHealthScreenState();
}

class _VehicleHealthScreenState extends State<VehicleHealthScreen> {
  VehicleHealth _draft = VehicleHealth.defaults;
  int? _vehicleId;
  String _vehicleName = '';
  bool _loaded = false;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final state = AppScope.of(context);
    final vehicle = state.vehicle;
    _vehicleId = vehicle?.vehicleId;
    _vehicleName = vehicle == null
        ? ''
        : '${vehicle.displayName} · ${vehicle.plateNumber}';
    _draft = state.healthFor(vehicle);
  }

  Future<void> _save() async {
    final state = AppScope.of(context);
    final vehicleId = _vehicleId ?? state.vehicle?.vehicleId;
    if (vehicleId == null) {
      showAppSnack(
        context,
        tr(context, 'editHealthNoVehicle'),
        icon: Icons.info_outline_rounded,
      );
      return;
    }
    setState(() => _busy = true);
    await state.saveVehicleHealth(vehicleId, _draft);
    if (!mounted) return;
    showAppSnack(
      context,
      tr(context, 'healthSaved'),
      icon: Icons.check_circle_outline_rounded,
    );
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final score = _draft.score;
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            PageHeader(
              title: tr(context, 'editHealth'),
              subtitle: _vehicleName.isEmpty ? null : _vehicleName,
            ),
            const SizedBox(height: 16),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Column(
                children: [
                  HealthGauge(
                    percent: score.toDouble(),
                    size: 168,
                    trackWidth: 8,
                    center: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$score%',
                          style: TextStyle(
                            fontSize: 32,
                            height: 1,
                            fontWeight: FontWeight.w800,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          tr(context, _draft.labelKey),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: c.gold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Text(
                      tr(context, 'editHealthHint'),
                      textAlign: TextAlign.center,
                      style: context.text.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _ReadingSlider(
              fieldKey: const Key('health_fuel'),
              icon: Icons.local_gas_station_rounded,
              label: tr(context, 'fuelPercentLabel'),
              valueLabel: '${_draft.fuelPercent.round()}%',
              value: _draft.fuelPercent,
              min: VehicleHealth.minFuelPercent,
              max: VehicleHealth.maxFuelPercent,
              divisions: 100,
              onChanged: (value) => setState(
                () => _draft = VehicleHealth(
                  fuelPercent: value,
                  batteryVolts: _draft.batteryVolts,
                  tirePsi: _draft.tirePsi,
                ),
              ),
            ),
            const SizedBox(height: 10),
            _ReadingSlider(
              fieldKey: const Key('health_battery'),
              icon: Icons.battery_charging_full_rounded,
              label: tr(context, 'batteryVoltsLabel'),
              valueLabel: '${_draft.batteryVolts.toStringAsFixed(1)}V',
              value: _draft.batteryVolts,
              min: VehicleHealth.minBatteryVolts,
              max: VehicleHealth.maxBatteryVolts,
              divisions: 50,
              onChanged: (value) => setState(
                () => _draft = VehicleHealth(
                  fuelPercent: _draft.fuelPercent,
                  batteryVolts: value,
                  tirePsi: _draft.tirePsi,
                ),
              ),
            ),
            const SizedBox(height: 10),
            _ReadingSlider(
              fieldKey: const Key('health_tire'),
              icon: Icons.tire_repair_rounded,
              label: tr(context, 'tirePressure'),
              valueLabel: '${_draft.tirePsi.round()} PSI',
              value: _draft.tirePsi,
              min: VehicleHealth.minTirePsi,
              max: VehicleHealth.maxTirePsi,
              divisions: 35,
              onChanged: (value) => setState(
                () => _draft = VehicleHealth(
                  fuelPercent: _draft.fuelPercent,
                  batteryVolts: _draft.batteryVolts,
                  tirePsi: value,
                ),
              ),
            ),
            const SizedBox(height: 18),
            GoldButton(
              label: tr(context, 'saveAction'),
              icon: Icons.save_outlined,
              height: 46,
              busy: _busy,
              onTap: _busy ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}

class _ReadingSlider extends StatelessWidget {
  const _ReadingSlider({
    required this.fieldKey,
    required this.icon,
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final Key fieldKey;
  final IconData icon;
  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      child: Column(
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: c.gold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
              ),
              Text(
                valueLabel,
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: c.gold,
                ),
              ),
            ],
          ),
          Slider(
            key: fieldKey,
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

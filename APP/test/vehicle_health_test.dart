import 'package:drivecare/api/drivecare_api.dart';
import 'package:drivecare/api/models.dart';
import 'package:drivecare/app_state.dart';
import 'package:drivecare/data/vehicle_health.dart';
import 'package:drivecare/screens/vehicle_health_screen.dart';
import 'package:drivecare/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('VehicleHealth score', () {
    test('demo readings score 94', () {
      expect(VehicleHealth.defaults.score, 94);

      expect(VehicleHealth.defaults.labelKey, 'goodHealth');
    });

    test('full readings score 100', () {
      const health = VehicleHealth(
        fuelPercent: 80,
        batteryVolts: 13.8,
        tirePsi: 32,
      );

      expect(health.score, 100);
      expect(health.labelKey, 'healthExcellent');
    });

    test('low fuel loses only the fuel weight', () {
      const health = VehicleHealth(
        fuelPercent: 0,
        batteryVolts: 12.6,
        tirePsi: 32,
      );

      // Battery 35 + tyres 45 = 80.
      expect(health.score, 80);
    });

    test('weak battery scores zero for that part', () {
      const health = VehicleHealth(
        fuelPercent: 50,
        batteryVolts: 11.4,
        tirePsi: 32,
      );

      // Fuel 20 + tyres 45 = 65.
      expect(health.score, 65);
    });

    test('tyre pressure far from 32 PSI scores zero for that part', () {
      const health = VehicleHealth(
        fuelPercent: 50,
        batteryVolts: 12.6,
        tirePsi: 40,
      );

      // Fuel 20 + battery 35 = 55.
      expect(health.score, 55);
    });

    test('all readings bad gives a poor score', () {
      const health = VehicleHealth(
        fuelPercent: 5,
        batteryVolts: 11.0,
        tirePsi: 45,
      );

      expect(health.score, 2);
      expect(health.labelKey, 'healthPoor');
    });

    test('values stay inside their limits', () {
      const health = VehicleHealth(
        fuelPercent: 300,
        batteryVolts: 99,
        tirePsi: -5,
      );

      final clamped = health.clamped();

      expect(clamped.fuelPercent, 100);
      expect(clamped.batteryVolts, 15);
      expect(clamped.tirePsi, 15);
    });

    test('survives a JSON round trip', () {
      const health = VehicleHealth(
        fuelPercent: 42,
        batteryVolts: 12.2,
        tirePsi: 29,
      );

      final copy = VehicleHealth.fromJson(health.toJson());

      expect(copy, health);
    });
  });

  testWidgets('the health screen saves the new readings', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(900, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final state = AppState()..enterDemoMode();
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const VehicleHealthScreen(),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('health_fuel')));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final saved = state.healthFor(state.vehicle);
    expect(saved.fuelPercent, isNot(VehicleHealth.defaults.fuelPercent));
  });

  test('AppState saves health per vehicle and reloads it', () async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(api: DriveCareApi(baseUrl: 'http://127.0.0.1:1'));
    const vehicle = Vehicle(
      vehicleId: 7,
      plateNumber: 'ABC 1234',
      make: 'Toyota',
      model: 'Corolla',
      modelYear: 2022,
      currentOdometerKm: 48000,
    );

    expect(state.healthFor(vehicle), VehicleHealth.defaults);

    await state.saveVehicleHealth(vehicle.vehicleId, VehicleHealth.defaults);

    expect(state.healthFor(vehicle), VehicleHealth.defaults);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AppState.healthStoreKey), isNotNull);
  });
}

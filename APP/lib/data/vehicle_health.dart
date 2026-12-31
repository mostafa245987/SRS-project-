/// Three live readings from the car, and the health score calculated from
/// them.
///
/// The score is a plain weighted sum, so the same numbers always give the same
/// result:
/// * fuel is full score at 50% or more (weight 20%)
/// * battery is full score at 12.6 V, zero at 11.6 V (weight 35%)
/// * tyre pressure is full score at 32 PSI, zero at 8 PSI away (weight 45%)
class VehicleHealth {
  const VehicleHealth({
    required this.fuelPercent,
    required this.batteryVolts,
    required this.tirePsi,
  });

  final double fuelPercent;
  final double batteryVolts;
  final double tirePsi;

  /// Demo starting point: 35% fuel, 12.6 V, 32 PSI, which scores 94%.
  static const VehicleHealth defaults = VehicleHealth(
    fuelPercent: 35,
    batteryVolts: 12.6,
    tirePsi: 32,
  );

  static const double fullFuelPercent = 50;
  static const double fullBatteryVolts = 12.6;
  static const double emptyBatteryVolts = 11.6;
  static const double recommendedTirePsi = 32;
  static const double tireDeviationPsi = 8;

  static const double minFuelPercent = 0;
  static const double maxFuelPercent = 100;
  static const double minBatteryVolts = 10;
  static const double maxBatteryVolts = 15;
  static const double minTirePsi = 15;
  static const double maxTirePsi = 50;

  double get _fuelScore =>
      (fuelPercent.clamp(minFuelPercent, maxFuelPercent) / fullFuelPercent)
          .clamp(0.0, 1.0);

  double get _batteryScore =>
      ((batteryVolts - emptyBatteryVolts) /
              (fullBatteryVolts - emptyBatteryVolts))
          .clamp(0.0, 1.0);

  double get _tireScore =>
      (1 - (tirePsi - recommendedTirePsi).abs() / tireDeviationPsi).clamp(
        0.0,
        1.0,
      );

  /// 0 to 100, rounded.
  int get score =>
      (100 * (0.20 * _fuelScore + 0.35 * _batteryScore + 0.45 * _tireScore))
          .round()
          .clamp(0, 100);

  /// Translation key for the score band.
  String get labelKey {
    if (score >= 95) return 'healthExcellent';
    if (score >= 75) return 'goodHealth';
    if (score >= 50) return 'healthFair';
    return 'healthPoor';
  }

  VehicleHealth clamped() => VehicleHealth(
    fuelPercent: fuelPercent.clamp(minFuelPercent, maxFuelPercent),
    batteryVolts: batteryVolts.clamp(minBatteryVolts, maxBatteryVolts),
    tirePsi: tirePsi.clamp(minTirePsi, maxTirePsi),
  );

  Map<String, dynamic> toJson() => {
    'fuel': fuelPercent,
    'battery': batteryVolts,
    'tire': tirePsi,
  };

  factory VehicleHealth.fromJson(Map<String, dynamic> json) {
    double read(Object? value, double fallback) =>
        value is num ? value.toDouble() : fallback;
    return VehicleHealth(
      fuelPercent: read(json['fuel'], defaults.fuelPercent),
      batteryVolts: read(json['battery'], defaults.batteryVolts),
      tirePsi: read(json['tire'], defaults.tirePsi),
    ).clamped();
  }

  @override
  bool operator ==(Object other) =>
      other is VehicleHealth &&
      other.fuelPercent == fuelPercent &&
      other.batteryVolts == batteryVolts &&
      other.tirePsi == tirePsi;

  @override
  int get hashCode => Object.hash(fuelPercent, batteryVolts, tirePsi);
}

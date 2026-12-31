import 'package:flutter/material.dart';

enum ServiceStatus { overdue, dueSoon, scheduled, completed }

class MaintenanceItem {
  const MaintenanceItem({
    required this.titleKey,
    required this.subtitleKey,
    required this.due,
    required this.cost,
    required this.icon,
    required this.status,
  });

  final String titleKey;
  final String subtitleKey;
  final String due;
  final int cost;
  final IconData icon;
  final ServiceStatus status;
}

class HistoryItem {
  const HistoryItem({
    required this.titleKey,
    required this.whenKey,
    required this.cost,
    required this.icon,
  });

  final String titleKey;
  final String whenKey;
  final int cost;
  final IconData icon;
}

class ServiceCenter {
  const ServiceCenter({
    required this.nameKey,
    required this.rating,
    required this.distanceKm,
    required this.closesAt,
    required this.price,
    required this.serviceKey,
    required this.points,
  });

  final String nameKey;
  final double rating;
  final double distanceKm;
  final String closesAt;
  final int price;
  final String serviceKey;
  final Offset points;
}

class DiagnosticSystem {
  const DiagnosticSystem({
    required this.titleKey,
    required this.detailKey,
    required this.icon,
    required this.passed,
  });

  final String titleKey;
  final String detailKey;
  final IconData icon;
  final bool passed;
}

class DriveCareData {
  static const List<MaintenanceItem> maintenance = [
    MaintenanceItem(
      titleKey: 'tireRotation',
      subtitleKey: 'tireRotationDesc',
      due: '400 km',
      cost: 40,
      icon: Icons.tire_repair_rounded,
      status: ServiceStatus.overdue,
    ),
    MaintenanceItem(
      titleKey: 'engineOil',
      subtitleKey: 'engineOilDesc',
      due: '1,200 km',
      cost: 120,
      icon: Icons.oil_barrel_rounded,
      status: ServiceStatus.dueSoon,
    ),
    MaintenanceItem(
      titleKey: 'brakeFluid',
      subtitleKey: 'brakeFluidDesc',
      due: '3,500 km',
      cost: 100,
      icon: Icons.water_drop_rounded,
      status: ServiceStatus.scheduled,
    ),
    MaintenanceItem(
      titleKey: 'cabinAir',
      subtitleKey: 'cabinAirDesc',
      due: '6,000 km',
      cost: 35,
      icon: Icons.air_rounded,
      status: ServiceStatus.scheduled,
    ),
  ];

  static const List<HistoryItem> history = [
    HistoryItem(
      titleKey: 'oilChange',
      whenKey: 'monthsAgo3',
      cost: 120,
      icon: Icons.oil_barrel_rounded,
    ),
    HistoryItem(
      titleKey: 'tireRotation',
      whenKey: 'monthsAgo6',
      cost: 40,
      icon: Icons.tire_repair_rounded,
    ),
    HistoryItem(
      titleKey: 'annualInspection',
      whenKey: 'yearAgo',
      cost: 80,
      icon: Icons.fact_check_rounded,
    ),
  ];

  static const List<ServiceCenter> centers = [
    ServiceCenter(
      nameKey: 'apex',
      rating: 4.9,
      distanceKm: 1.4,
      closesAt: '7:00 PM',
      price: 55,
      serviceKey: 'oilService',
      points: Offset(0.32, 0.42),
    ),
    ServiceCenter(
      nameKey: 'precision',
      rating: 4.8,
      distanceKm: 2.3,
      closesAt: '6:00 PM',
      price: 45,
      serviceKey: 'diagnosticsService',
      points: Offset(0.68, 0.64),
    ),
  ];

  static const List<DiagnosticSystem> systems = [
    DiagnosticSystem(
      titleKey: 'enginePowertrain',
      detailKey: 'engineDetail',
      icon: Icons.settings_suggest_rounded,
      passed: true,
    ),
    DiagnosticSystem(
      titleKey: 'brakingAbs',
      detailKey: 'brakeDetail',
      icon: Icons.disc_full_rounded,
      passed: true,
    ),
    DiagnosticSystem(
      titleKey: 'electricalBattery',
      detailKey: 'batteryVoltage',
      icon: Icons.bolt_rounded,
      passed: false,
    ),
    DiagnosticSystem(
      titleKey: 'emissionsExhaust',
      detailKey: 'emissionDetail',
      icon: Icons.air_rounded,
      passed: true,
    ),
  ];

  static const List<double> monthlyExpenses = [38, 55, 34, 66, 48, 80];
  static const List<int> expenseMonths = [1, 2, 3, 4, 5, 6];
  static const List<double> fuelTrend = [42, 36, 39, 30, 33, 28, 32.8];
  static const List<double> batteryTrend = [6.2, 5.9, 5.6, 5.4, 5.3, 5.2, 5.15];
}

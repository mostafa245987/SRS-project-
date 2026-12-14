import '../utils/app_enums.dart';

/// Clearly labeled DEMO / MOCK data models for the Customer Home pilot.
/// Field names mirror `vehicles`, `service_orders`, and `appointments`
/// in `ERD/Car_Maintenance_Center_Final.sql`.
class DemoVehicleSummary {
  const DemoVehicleSummary({
    required this.plateNumber,
    required this.make,
    required this.model,
    required this.modelYear,
    required this.currentOdometerKm,
    this.imageAssetPath,
  });

  final String plateNumber;
  final String make;
  final String model;
  final int modelYear;
  final int currentOdometerKm;

  /// Local static 3D studio render asset path. Falls back gracefully to the
  /// matte painter car if unavailable.
  final String? imageAssetPath;

  String get displayName => '$modelYear $make $model';
}

class DemoActiveServiceOrder {
  const DemoActiveServiceOrder({
    this.serviceOrderId,
    required this.orderNumber,
    required this.status,
    required this.reportedProblem,
    required this.technicianUpdate,
    this.estimatedCompletionLabel,
    this.waitingPartNote,
    this.cancellationReason,
  });

  final int? serviceOrderId;
  final String orderNumber;
  final JobStatus status;
  final String reportedProblem;

  /// One short, plain technician update shown inside the navy hero.
  final String technicianUpdate;

  /// Known ETA formatted for display. Keep null when ETA is not confirmed —
  /// never fabricate an ETA.
  final String? estimatedCompletionLabel;

  /// Waiting reason shown when status is `JobStatus.waitingForParts`.
  final String? waitingPartNote;

  /// Reason shown when status is `JobStatus.cancelled`.
  final String? cancellationReason;
}

class DemoUpcomingAppointment {
  const DemoUpcomingAppointment({
    required this.appointmentNumber,
    required this.requestedDateTimeLabel,
    required this.requestedServices,
    required this.problemDescription,
  });

  final String appointmentNumber;
  final String requestedDateTimeLabel;
  final List<String> requestedServices;
  final String problemDescription;
}

class CustomerHomeDemoState {
  const CustomerHomeDemoState({
    required this.scenario,
    required this.isLoading,
    this.errorMessage,
    this.vehicle,
    this.activeOrder,
    this.upcomingAppointment,
  });

  final CustomerHomeScenario scenario;
  final bool isLoading;
  final String? errorMessage;
  final DemoVehicleSummary? vehicle;
  final DemoActiveServiceOrder? activeOrder;
  final DemoUpcomingAppointment? upcomingAppointment;
}

/// Pilot demo scenarios available behind the demo-only control.
enum CustomerHomeScenario {
  activeWithEta('Active Service (Known ETA)'),
  waitingForPartsUnknownEta('Waiting for Parts (Unknown ETA)'),
  cancelledOrder('Cancelled Service'),
  upcomingAppointment('Upcoming Appointment'),
  vehicleNoService('Vehicle Ready (No Active Service)'),
  noVehicle('No Vehicle Registered'),
  loading('Loading State'),
  error('Error State');

  const CustomerHomeScenario(this.label);
  final String label;
}

/// Static mock data provider for the Customer Home demo pass.
class MockCustomerHomeData {
  MockCustomerHomeData._();

  static const DemoVehicleSummary demoVehicle = DemoVehicleSummary(
    plateNumber: 'ABC 4821',
    make: 'Toyota',
    model: 'Corolla',
    modelYear: 2022,
    currentOdometerKm: 48250,
    imageAssetPath: 'assets/images/corolla_2022_silver_pedestal.png',
  );

  static CustomerHomeDemoState stateFor(CustomerHomeScenario scenario) {
    switch (scenario) {
      case CustomerHomeScenario.activeWithEta:
        return const CustomerHomeDemoState(
          scenario: CustomerHomeScenario.activeWithEta,
          isLoading: false,
          vehicle: demoVehicle,
          activeOrder: DemoActiveServiceOrder(
            orderNumber: 'SO-2026-0142',
            status: JobStatus.inService,
            reportedProblem: 'Periodic 50,000 km maintenance and brake check',
            technicianUpdate:
                'Inspection finished; technician is servicing the front brakes.',
            estimatedCompletionLabel: 'Today, 4:30 PM',
          ),
        );

      case CustomerHomeScenario.waitingForPartsUnknownEta:
        return const CustomerHomeDemoState(
          scenario: CustomerHomeScenario.waitingForPartsUnknownEta,
          isLoading: false,
          vehicle: demoVehicle,
          activeOrder: DemoActiveServiceOrder(
            orderNumber: 'SO-2026-0142',
            status: JobStatus.waitingForParts,
            reportedProblem: 'Front brake pad replacement and rotor inspection',
            technicianUpdate:
                'Waiting on front ceramic brake pad set (out of stock).',
            estimatedCompletionLabel: null,
            waitingPartNote: 'Front ceramic brake pad set (out of stock)',
          ),
        );

      case CustomerHomeScenario.cancelledOrder:
        return const CustomerHomeDemoState(
          scenario: CustomerHomeScenario.cancelledOrder,
          isLoading: false,
          vehicle: demoVehicle,
          activeOrder: DemoActiveServiceOrder(
            orderNumber: 'SO-2026-0139',
            status: JobStatus.cancelled,
            reportedProblem: 'AC compressor noise inspection',
            technicianUpdate:
                'Order closed before completion after the revised estimate was declined.',
            estimatedCompletionLabel: null,
            cancellationReason: 'Customer declined the revised repair estimate.',
          ),
        );

      case CustomerHomeScenario.upcomingAppointment:
        return const CustomerHomeDemoState(
          scenario: CustomerHomeScenario.upcomingAppointment,
          isLoading: false,
          vehicle: demoVehicle,
          upcomingAppointment: DemoUpcomingAppointment(
            appointmentNumber: 'APT-2026-0087',
            requestedDateTimeLabel: 'Mon, Dec 14 at 10:00 AM',
            requestedServices: ['Engine Oil & Filter', 'Tire Rotation'],
            problemDescription: 'Routine 6-month preventive maintenance visit.',
          ),
        );

      case CustomerHomeScenario.vehicleNoService:
        return const CustomerHomeDemoState(
          scenario: CustomerHomeScenario.vehicleNoService,
          isLoading: false,
          vehicle: demoVehicle,
        );

      case CustomerHomeScenario.noVehicle:
        return const CustomerHomeDemoState(
          scenario: CustomerHomeScenario.noVehicle,
          isLoading: false,
        );

      case CustomerHomeScenario.loading:
        return const CustomerHomeDemoState(
          scenario: CustomerHomeScenario.loading,
          isLoading: true,
        );

      case CustomerHomeScenario.error:
        return const CustomerHomeDemoState(
          scenario: CustomerHomeScenario.error,
          isLoading: false,
          errorMessage:
              'Unable to load your latest service status. Check your connection and try again.',
        );
    }
  }
}

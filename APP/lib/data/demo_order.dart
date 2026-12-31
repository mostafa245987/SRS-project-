import '../api/models.dart';

/// Offline Demo Mode fixtures. No network call reads these.
class DemoOrderData {
  DemoOrderData._();

  static const Vehicle primaryVehicle = Vehicle(
    vehicleId: 1,
    plateNumber: 'ABC 8291',
    make: 'Toyota',
    model: 'Corolla',
    modelYear: 2022,
    currentOdometerKm: 48250,
  );

  static const Vehicle secondVehicle = Vehicle(
    vehicleId: 2,
    plateNumber: 'XYZ 4410',
    make: 'Honda',
    model: 'Civic',
    modelYear: 2021,
    currentOdometerKm: 61420,
  );

  static const List<Vehicle> vehicles = [primaryVehicle, secondVehicle];

  static const ActiveOrder activeOrder = ActiveOrder(
    serviceOrderId: 142,
    orderNumber: 'SO-2026-0142',
    status: JobStatus.inService,
    statusSummary: 'Technician is servicing the front brakes.',
    estimatedCompletionLabel: 'Today, 4:30 PM',
  );

  static const CustomerOrderDetails orderDetails = CustomerOrderDetails(
    serviceOrderId: 142,
    orderNumber: 'SO-2026-0142',
    status: JobStatus.inService,
    statusSummary: 'Technician is servicing the front brakes.',
    plateNumber: 'ABC 8291',
    vehicleName: '2022 Toyota Corolla',
    currentOdometerKm: 48250,
    reportedProblem: 'Squeal from the front when braking.',
    estimatedCompletionLabel: 'Today, 4:30 PM',
    estimate: CustomerEstimate(
      versionNumber: 1,
      versionHash: 'demo-hash',
      currency: 'EGP',
      total: '2,450.00',
      servicesSubtotal: '1,850.00',
      partsSubtotal: '600.00',
      customerNotes: 'Front brake service.',
      decision: 'APPROVED',
      items: [
        EstimateItem(
          description: 'Front brake pads',
          quantity: '1',
          unitPrice: '600.00',
          lineTotal: '600.00',
          lineType: 'PART',
        ),
        EstimateItem(
          description: 'Brake service',
          quantity: '1',
          unitPrice: '1,850.00',
          lineTotal: '1,850.00',
          lineType: 'SERVICE',
        ),
      ],
    ),
  );
}

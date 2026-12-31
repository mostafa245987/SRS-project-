import '../api/models.dart';

/// Offline Demo Mode fixtures for the technician, advisor and admin
/// workspaces. Nothing here is loaded from the network.
class DemoStaffData {
  DemoStaffData._();

  // ── Technician ─────────────────────────────────────────────────────────────

  static const List<TechOrder> techOrders = [
    TechOrder(
      serviceOrderId: 142,
      orderNumber: 'SO-2026-0142',
      status: JobStatus.inService,
      plateNumber: 'ABC 8291',
      vehicleName: '2022 Toyota Corolla',
      reportedProblem: 'Squeal from the front when braking.',
      estimatedCompletionLabel: 'Today, 4:30 PM',
      estimateApproved: true,
    ),
    TechOrder(
      serviceOrderId: 143,
      orderNumber: 'SO-2026-0143',
      status: JobStatus.waitingForParts,
      plateNumber: 'XYZ 4410',
      vehicleName: '2021 Honda Civic',
      reportedProblem: 'Brake pedal feels soft.',
      estimatedCompletionLabel: 'Tomorrow, 11:00 AM',
      estimateApproved: true,
    ),
    TechOrder(
      serviceOrderId: 137,
      orderNumber: 'SO-2026-0137',
      status: JobStatus.pending,
      plateNumber: 'DEF 2207',
      vehicleName: '2020 Hyundai Elantra',
      reportedProblem: 'Oil change and full inspection.',
      estimateApproved: false,
      allowedNextStatuses: [],
    ),
    TechOrder(
      serviceOrderId: 121,
      orderNumber: 'SO-2026-0121',
      status: JobStatus.completed,
      plateNumber: 'JKL 9081',
      vehicleName: '2019 Kia Sportage',
      reportedProblem: 'AC not cooling.',
      estimateApproved: true,
    ),
  ];

  static TechnicianOrderWork technicianWork(int serviceOrderId) {
    final order = techOrders.firstWhere(
      (item) => item.serviceOrderId == serviceOrderId,
      orElse: () => techOrders.first,
    );
    final active = order.status == JobStatus.inService;
    return TechnicianOrderWork(
      serviceOrderId: order.serviceOrderId,
      orderNumber: order.orderNumber,
      status: order.status,
      plateNumber: order.plateNumber,
      vehicleName: order.vehicleName,
      reportedProblem: order.reportedProblem,
      canEditWork: active,
      estimatedCompletionLabel: order.estimatedCompletionLabel,
      items: [
        WorkItem(
          itemId: 501,
          serviceName: 'Brake service',
          quantity: '1',
          workStatus: active ? 'IN_PROGRESS' : 'DONE',
          laborMinutes: 90,
          workNotes: 'Pads measured at 3 mm.',
        ),
        WorkItem(
          itemId: 502,
          serviceName: 'Brake fluid flush',
          quantity: '1',
          workStatus: 'PLANNED',
          laborMinutes: 45,
        ),
      ],
      logs: [
        WorkLogEntry(
          workLogId: 9001,
          activityDescription: 'Front pads measured and photographed.',
          diagnosticResult: 'Pad thickness 3 mm on both sides.',
          technicianName: 'Omar Samir',
          createdAtIso: '2026-12-14T09:10:00.000Z',
        ),
      ],
    );
  }

  // ── Service advisor ────────────────────────────────────────────────────────

  static const List<AdvisorOrder> advisorOrders = [
    AdvisorOrder(
      serviceOrderId: 144,
      orderNumber: 'SO-2026-0144',
      status: JobStatus.pending,
      customerName: 'Mona Ali',
      plateNumber: 'LMN 7712',
      vehicleName: '2023 Nissan Sunny',
      reportedProblem: 'Engine light on after refuelling.',
      estimateApproved: false,
    ),
    AdvisorOrder(
      serviceOrderId: 142,
      orderNumber: 'SO-2026-0142',
      status: JobStatus.inService,
      customerName: 'Alex Hassan',
      plateNumber: 'ABC 8291',
      vehicleName: '2022 Toyota Corolla',
      reportedProblem: 'Squeal from the front when braking.',
      estimateApproved: true,
      estimatedCompletionLabel: 'Today, 4:30 PM',
      assignedTechnicianName: 'Omar Samir',
      assignedTechnicianId: 3,
    ),
    AdvisorOrder(
      serviceOrderId: 143,
      orderNumber: 'SO-2026-0143',
      status: JobStatus.waitingForParts,
      customerName: 'Sara Adel',
      plateNumber: 'XYZ 4410',
      vehicleName: '2021 Honda Civic',
      reportedProblem: 'Brake pedal feels soft.',
      estimateApproved: true,
      estimatedCompletionLabel: 'Tomorrow, 11:00 AM',
      assignedTechnicianName: 'Nour Fathy',
      assignedTechnicianId: 4,
    ),
    AdvisorOrder(
      serviceOrderId: 138,
      orderNumber: 'SO-2026-0138',
      status: JobStatus.completed,
      customerName: 'Hassan Karim',
      plateNumber: 'GHI 3345',
      vehicleName: '2020 Hyundai Elantra',
      reportedProblem: 'Suspension noise over speed bumps.',
      estimateApproved: true,
    ),
    AdvisorOrder(
      serviceOrderId: 121,
      orderNumber: 'SO-2026-0121',
      status: JobStatus.delivered,
      customerName: 'Dina Fouad',
      plateNumber: 'JKL 9081',
      vehicleName: '2019 Kia Sportage',
      reportedProblem: 'AC not cooling.',
      estimateApproved: true,
    ),
  ];

  static const List<TechnicianSummary> technicians = [
    TechnicianSummary(employeeId: 3, fullName: 'Omar Samir', username: 'omar'),
    TechnicianSummary(employeeId: 4, fullName: 'Nour Fathy', username: 'nour'),
  ];

  static const List<StaffCustomer> customers = [
    StaffCustomer(
      customerId: 11,
      fullName: 'Mona Ali',
      phone: '0100 111 2233',
      email: 'mona@example.com',
      address: 'Nasr City, Cairo',
      username: 'mona',
      isActive: true,
      hasLogin: true,
      vehicles: [
        StaffVehicle(
          vehicleId: 31,
          plateNumber: 'LMN 7712',
          make: 'Nissan',
          model: 'Sunny',
          modelYear: 2023,
          currentOdometerKm: 21400,
          vin: 'JN1CAM7E1LM000111',
        ),
      ],
    ),
    StaffCustomer(
      customerId: 12,
      fullName: 'Alex Hassan',
      phone: '0122 445 6677',
      email: 'alex@example.com',
      address: 'Maadi, Cairo',
      username: 'alex',
      isActive: true,
      hasLogin: true,
      vehicles: [
        StaffVehicle(
          vehicleId: 32,
          plateNumber: 'ABC 8291',
          make: 'Toyota',
          model: 'Corolla',
          modelYear: 2022,
          currentOdometerKm: 48250,
          vin: 'JTDBR32E720123456',
        ),
      ],
    ),
    StaffCustomer(
      customerId: 13,
      fullName: 'Sara Adel',
      phone: '0155 778 9900',
      isActive: false,
      vehicles: [
        StaffVehicle(
          vehicleId: 33,
          plateNumber: 'XYZ 4410',
          make: 'Honda',
          model: 'Civic',
          modelYear: 2021,
          currentOdometerKm: 61420,
        ),
      ],
    ),
  ];

  static const List<Appointment> appointments = [
    Appointment(
      appointmentId: 71,
      appointmentNumber: 'AP-2026-0071',
      status: 'BOOKED',
      requestedDateTimeIso: '2026-12-14T10:00:00.000Z',
      requestedServices: ['Oil change'],
      problemDescription: 'Routine oil change.',
      plateNumber: 'LMN 7712',
      vehicleName: '2023 Nissan Sunny',
    ),
    Appointment(
      appointmentId: 72,
      appointmentNumber: 'AP-2026-0072',
      status: 'BOOKED',
      requestedDateTimeIso: '2026-12-14T13:30:00.000Z',
      requestedServices: ['Brake inspection'],
      problemDescription: 'Slight vibration when braking.',
      plateNumber: 'GHI 3345',
      vehicleName: '2020 Hyundai Elantra',
    ),
  ];

  // ── Spare parts (advisor, technician and admin) ────────────────────────────

  static const List<SparePart> parts = [
    SparePart(
      partId: 1,
      partNumber: 'BRK-PAD-001',
      name: 'Front ceramic brake pad set',
      quantityInStock: 0,
      reorderLevel: 5,
      unitPrice: '1450.00',
    ),
    SparePart(
      partId: 2,
      partNumber: 'OIL-FLT-114',
      name: 'Oil filter',
      quantityInStock: 24,
      reorderLevel: 6,
      unitPrice: '180.00',
    ),
    SparePart(
      partId: 3,
      partNumber: 'SPK-PLG-77',
      name: 'Iridium spark plug',
      quantityInStock: 3,
      reorderLevel: 8,
      unitPrice: '260.00',
    ),
  ];

  static const List<OrderPart> orderParts = [
    OrderPart(
      partUsageId: 1,
      partId: 1,
      partNumber: 'BRK-PAD-001',
      partName: 'Front ceramic brake pad set',
      quantityRequested: 1,
      status: 'AVAILABLE',
      notes: 'Front axle only.',
    ),
  ];

  // ── Admin ──────────────────────────────────────────────────────────────────

  static const AdminOverview adminOverview = AdminOverview(
    statusCounts: {
      'PENDING': 4,
      'IN_SERVICE': 3,
      'WAITING_FOR_PARTS': 2,
      'COMPLETED': 6,
      'DELIVERED': 11,
      'CANCELLED': 1,
    },
    overdueOrders: [
      OverdueOrder(
        serviceOrderId: 143,
        orderNumber: 'SO-2026-0143',
        status: JobStatus.waitingForParts,
        customerName: 'Sara Adel',
        vehicleName: '2021 Honda Civic',
        estimatedCompletionLabel: 'Yesterday, 5:00 PM',
      ),
    ],
    lowStockParts: [
      LowStockPart(
        partId: 8,
        partNumber: 'BP-1140',
        name: 'Front brake pad set',
        quantityInStock: 2,
        reorderLevel: 6,
      ),
    ],
  );

  static const List<Employee> employees = [
    Employee(
      employeeId: 1,
      userId: 1,
      username: 'admin',
      fullName: 'Demo Admin',
      role: UserRole.admin,
      isActive: true,
      email: 'admin@autocare.example',
    ),
    Employee(
      employeeId: 2,
      userId: 2,
      username: 'mona.advisor',
      fullName: 'Mona Adel',
      role: UserRole.serviceAdvisor,
      isActive: true,
      phone: '0100 555 1122',
      email: 'mona.advisor@autocare.example',
    ),
    Employee(
      employeeId: 3,
      userId: 3,
      username: 'omar',
      fullName: 'Omar Samir',
      role: UserRole.technician,
      isActive: true,
      specialty: 'Brakes and suspension',
      email: 'omar@autocare.example',
    ),
    Employee(
      employeeId: 4,
      userId: 4,
      username: 'nour',
      fullName: 'Nour Fathy',
      role: UserRole.technician,
      isActive: false,
      specialty: 'Electrical',
      email: 'nour@autocare.example',
    ),
  ];

  static const List<CatalogServiceType> adminServiceTypes = [
    CatalogServiceType(
      serviceTypeId: 1,
      name: 'Oil change',
      price: '850.00',
      isActive: true,
    ),
    CatalogServiceType(
      serviceTypeId: 2,
      name: 'Brake service',
      price: '1850.00',
      isActive: true,
    ),
    CatalogServiceType(
      serviceTypeId: 3,
      name: 'Full inspection',
      price: '450.00',
      isActive: true,
    ),
    CatalogServiceType(
      serviceTypeId: 4,
      name: 'Wheel alignment',
      price: '600.00',
      isActive: false,
    ),
  ];
}

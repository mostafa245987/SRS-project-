/// Data models that mirror the AutoCare MySQL schema and API responses.
library;

enum UserRole {
  admin('ADMIN', 'Administrator'),
  serviceAdvisor('SERVICE_ADVISOR', 'Service Advisor'),
  technician('TECHNICIAN', 'Technician'),
  customer('CUSTOMER', 'Customer');

  const UserRole(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static UserRole parse(String? value) => UserRole.values.firstWhere(
    (role) => role.dbValue == value,
    orElse: () => UserRole.customer,
  );
}

enum JobStatus {
  pending('PENDING', 'Pending'),
  inService('IN_SERVICE', 'In Service'),
  waitingForParts('WAITING_FOR_PARTS', 'Waiting for Parts'),
  completed('COMPLETED', 'Completed'),
  delivered('DELIVERED', 'Delivered'),
  cancelled('CANCELLED', 'Cancelled');

  const JobStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static JobStatus parse(String? value) => JobStatus.values.firstWhere(
    (status) => status.dbValue == value,
    orElse: () => JobStatus.pending,
  );
}

class AuthSession {
  const AuthSession({
    required this.token,
    required this.userId,
    required this.username,
    required this.role,
    required this.fullName,
  });

  final String token;
  final int userId;
  final String username;
  final UserRole role;
  final String fullName;
}

class Vehicle {
  const Vehicle({
    required this.vehicleId,
    required this.plateNumber,
    required this.make,
    required this.model,
    required this.modelYear,
    required this.currentOdometerKm,
  });

  final int vehicleId;
  final String plateNumber;
  final String make;
  final String model;
  final int modelYear;
  final int currentOdometerKm;

  String get displayName => '$modelYear $make $model';

  factory Vehicle.fromJson(Map<String, dynamic> json) => Vehicle(
    vehicleId: _int(json['vehicleId']),
    plateNumber: _text(json['plateNumber']),
    make: _text(json['make']),
    model: _text(json['model']),
    modelYear: _int(json['modelYear']),
    currentOdometerKm: _int(json['currentOdometerKm']),
  );
}

class ActiveOrder {
  const ActiveOrder({
    required this.orderNumber,
    required this.status,
    required this.statusSummary,
    this.serviceOrderId,
    this.estimatedCompletionLabel,
    this.waitingReasonLabel,
    this.cancellationReason,
  });

  final int? serviceOrderId;
  final String orderNumber;
  final JobStatus status;
  final String statusSummary;
  final String? estimatedCompletionLabel;
  final String? waitingReasonLabel;
  final String? cancellationReason;
}

class Appointment {
  const Appointment({
    required this.appointmentId,
    required this.appointmentNumber,
    required this.status,
    required this.requestedDateTimeIso,
    required this.requestedServices,
    this.problemDescription,
    this.plateNumber,
    this.vehicleName,
    this.serviceTypeIds = const [],
  });

  final int appointmentId;
  final String appointmentNumber;
  final String status;
  final String requestedDateTimeIso;
  final List<String> requestedServices;
  final String? problemDescription;
  final String? plateNumber;
  final String? vehicleName;
  final List<int> serviceTypeIds;

  factory Appointment.fromJson(Map<String, dynamic> json) {
    final services = <String>[];
    final ids = <int>[];
    final raw = json['services'] ?? json['requestedServices'];
    if (raw is List) {
      for (final item in raw) {
        if (item is String) {
          services.add(item);
        } else if (item is Map) {
          final map = item.cast<String, dynamic>();
          services.add(_text(map['name']));
          if (map['serviceTypeId'] is num) {
            ids.add((map['serviceTypeId'] as num).toInt());
          }
        }
      }
    }
    return Appointment(
      appointmentId: _int(json['appointmentId']),
      appointmentNumber: _text(json['appointmentNumber']),
      status: _text(json['status'], 'BOOKED'),
      requestedDateTimeIso: _text(json['requestedDateTime']),
      requestedServices: services,
      problemDescription: _textOrNull(json['problemDescription']),
      plateNumber: _textOrNull(json['plateNumber']),
      vehicleName: _textOrNull(json['vehicleName']),
      serviceTypeIds: ids,
    );
  }
}

class HomeSnapshot {
  const HomeSnapshot({
    this.vehicle,
    this.activeOrder,
    this.upcomingAppointment,
    this.vehicles = const [],
  });

  final Vehicle? vehicle;
  final ActiveOrder? activeOrder;
  final Appointment? upcomingAppointment;
  final List<Vehicle> vehicles;

  HomeSnapshot copyWith({List<Vehicle>? vehicles}) => HomeSnapshot(
    vehicle: vehicle,
    activeOrder: activeOrder,
    upcomingAppointment: upcomingAppointment,
    vehicles: vehicles ?? this.vehicles,
  );
}

class ServiceType {
  const ServiceType({
    required this.serviceTypeId,
    required this.name,
    required this.priceCents,
    required this.price,
    this.description,
  });

  final int serviceTypeId;
  final String name;
  final int priceCents;
  final String price;
  final String? description;

  factory ServiceType.fromJson(Map<String, dynamic> json) => ServiceType(
    serviceTypeId: _int(json['serviceTypeId']),
    name: _text(json['name']),
    priceCents: _int(json['standardPriceCents']),
    price: _text(json['standardPrice']),
    description: _textOrNull(json['description']),
  );
}

class HistoryVisit {
  const HistoryVisit({
    required this.orderNumber,
    required this.status,
    required this.receivedAtIso,
    required this.total,
    required this.services,
    this.odometerInKm,
    this.invoiceNumber,
    this.serviceOrderId,
  });

  final String orderNumber;
  final JobStatus status;
  final String receivedAtIso;
  final String total;
  final List<String> services;
  final int? odometerInKm;
  final String? invoiceNumber;
  final int? serviceOrderId;

  factory HistoryVisit.fromJson(Map<String, dynamic> json) {
    final services = <String>[];
    final raw = json['services'] ?? json['items'];
    if (raw is List) {
      for (final item in raw) {
        if (item is String) {
          services.add(item);
        } else if (item is Map) {
          services.add(_text(item['name'] ?? item['description']));
        }
      }
    }
    final invoice = json['invoice'];
    return HistoryVisit(
      orderNumber: _text(json['orderNumber'], 'Service'),
      status: JobStatus.parse(json['status'] as String?),
      receivedAtIso: _text(json['receivedAt'] ?? json['received_at']),
      total: _text(json['total'] ?? json['finalCost'] ?? json['totalAmount']),
      services: services,
      odometerInKm: json['odometerInKm'] is num
          ? (json['odometerInKm'] as num).toInt()
          : null,
      serviceOrderId: json['serviceOrderId'] is num
          ? (json['serviceOrderId'] as num).toInt()
          : null,
      invoiceNumber: _textOrNull(
        json['invoiceNumber'] ??
            (invoice is Map ? invoice['invoiceNumber'] : null),
      ),
    );
  }
}

class AppNotification {
  const AppNotification({
    required this.notificationId,
    required this.title,
    required this.body,
    required this.isRead,
    this.createdAtIso,
    this.type,
  });

  final int notificationId;
  final String title;
  final String body;
  final bool isRead;
  final String? createdAtIso;
  final String? type;

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        notificationId: _int(json['notificationId']),
        title: _text(json['title'], 'Notification'),
        body: _text(json['body'] ?? json['message']),
        isRead: json['isRead'] == true,
        createdAtIso: _textOrNull(json['createdAt']),
        type: _textOrNull(json['type']),
      );
}

class ChatReply {
  const ChatReply({
    required this.reply,
    required this.urgent,
    required this.possibleCauses,
    required this.followUpQuestions,
    this.safetyNotice,
    this.suggestedBookingSummary,
  });

  final String reply;
  final bool urgent;
  final List<String> possibleCauses;
  final List<String> followUpQuestions;
  final String? safetyNotice;
  final String? suggestedBookingSummary;

  factory ChatReply.fromJson(Map<String, dynamic> json) => ChatReply(
    reply: _text(json['reply']),
    urgent: json['urgentSafetyWarning'] == true,
    possibleCauses: _strings(json['possibleCauses']),
    followUpQuestions: _strings(json['followUpQuestions']),
    safetyNotice: _textOrNull(json['safetyNotice']),
    suggestedBookingSummary: _textOrNull(json['suggestedBookingSummary']),
  );
}

class EstimateItem {
  const EstimateItem({
    required this.description,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
    required this.lineType,
  });

  final String description;
  final String quantity;
  final String unitPrice;
  final String lineTotal;
  final String lineType;

  factory EstimateItem.fromJson(Map<String, dynamic> json) => EstimateItem(
    description: _text(json['description']),
    quantity: _text(json['quantity']),
    unitPrice: _text(json['unitPrice']),
    lineTotal: _text(json['lineTotal']),
    lineType: _text(json['lineType']),
  );
}

class CustomerEstimate {
  const CustomerEstimate({
    required this.versionNumber,
    required this.versionHash,
    required this.currency,
    required this.total,
    required this.servicesSubtotal,
    required this.partsSubtotal,
    required this.items,
    this.customerNotes,
    this.decision,
  });

  final int versionNumber;
  final String versionHash;
  final String currency;
  final String total;
  final String servicesSubtotal;
  final String partsSubtotal;
  final List<EstimateItem> items;
  final String? customerNotes;
  final String? decision;

  /// Only an undecided estimate can be approved or declined.
  bool get needsDecision => decision == null;

  factory CustomerEstimate.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final current = json['currentDecision'];
    return CustomerEstimate(
      versionNumber: _int(json['versionNumber']),
      versionHash: _text(json['versionHash']),
      currency: _text(json['currency'], 'EGP'),
      total: _text(json['total']),
      servicesSubtotal: _text(json['servicesSubtotal']),
      partsSubtotal: _text(json['partsSubtotal']),
      customerNotes: _textOrNull(json['customerNotes']),
      decision: current is Map ? _textOrNull(current['decision']) : null,
      items: rawItems is List
          ? rawItems
                .whereType<Map>()
                .map((item) => EstimateItem.fromJson(item.cast<String, dynamic>()))
                .toList()
          : const [],
    );
  }
}

/// Customer-safe view of a service order. Workshop-only fields are never read.
class CustomerOrderDetails {
  const CustomerOrderDetails({
    required this.serviceOrderId,
    required this.orderNumber,
    required this.status,
    required this.statusSummary,
    required this.plateNumber,
    required this.vehicleName,
    required this.currentOdometerKm,
    this.reportedProblem,
    this.estimatedCompletionLabel,
    this.waitingReasonLabel,
    this.cancellationReason,
    this.estimate,
  });

  final int serviceOrderId;
  final String orderNumber;
  final JobStatus status;
  final String statusSummary;
  final String plateNumber;
  final String vehicleName;
  final int currentOdometerKm;
  final String? reportedProblem;
  final String? estimatedCompletionLabel;
  final String? waitingReasonLabel;
  final String? cancellationReason;
  final CustomerEstimate? estimate;

  bool get canDecideEstimate =>
      status == JobStatus.pending && estimate != null && estimate!.needsDecision;

  factory CustomerOrderDetails.fromJson(Map<String, dynamic> json) {
    final order = (json['order'] as Map?)?.cast<String, dynamic>() ?? json;
    final vehicle =
        (order['vehicle'] as Map?)?.cast<String, dynamic>() ?? const {};
    final estimateJson = json['estimate'] ?? order['estimate'];
    return CustomerOrderDetails(
      serviceOrderId: _int(order['serviceOrderId']),
      orderNumber: _text(order['orderNumber']),
      status: JobStatus.parse(order['status'] as String?),
      statusSummary: _text(order['statusSummary']),
      plateNumber: _text(vehicle['plateNumber']),
      vehicleName: vehicle.isEmpty
          ? ''
          : '${_int(vehicle['modelYear'])} ${_text(vehicle['make'])} ${_text(vehicle['model'])}'.trim(),
      currentOdometerKm: _int(vehicle['currentOdometerKm']),
      reportedProblem: _textOrNull(order['reportedProblem']),
      estimatedCompletionLabel: _textOrNull(order['estimatedCompletion']),
      waitingReasonLabel: _textOrNull(order['waitingReasonLabel']),
      cancellationReason: _textOrNull(order['cancellationReason']),
      estimate: estimateJson is Map
          ? CustomerEstimate.fromJson(estimateJson.cast<String, dynamic>())
          : null,
    );
  }
}

class DiagnosticField {
  const DiagnosticField({required this.name, required this.unit, this.min, this.max});

  final String name;
  final String unit;
  final double? min;
  final double? max;
}

class DiagnosticPrediction {
  const DiagnosticPrediction({
    required this.labels,
    required this.scores,
    required this.readings,
    required this.fictionalOnly,
    this.bestLabel,
    this.classId,
  });

  final List<String> labels;
  final List<double> scores;
  final Map<String, double> readings;
  final bool fictionalOnly;
  final String? bestLabel;
  final int? classId;
}

// ── Technician workspace ────────────────────────────────────────────────────

class TechOrder {
  const TechOrder({
    required this.serviceOrderId,
    required this.orderNumber,
    required this.status,
    required this.plateNumber,
    required this.vehicleName,
    required this.reportedProblem,
    this.estimatedCompletionLabel,
    this.estimateApproved = false,
    this.allowedNextStatuses = const [],
  });

  final int serviceOrderId;
  final String orderNumber;
  final JobStatus status;
  final String plateNumber;
  final String vehicleName;
  final String reportedProblem;
  final String? estimatedCompletionLabel;
  final bool estimateApproved;
  final List<String> allowedNextStatuses;

  bool get isActive =>
      status == JobStatus.inService || status == JobStatus.waitingForParts;

  bool get isClosed =>
      status == JobStatus.completed ||
      status == JobStatus.delivered ||
      status == JobStatus.cancelled;

  factory TechOrder.fromJson(Map<String, dynamic> json) => TechOrder(
    serviceOrderId: _int(json['serviceOrderId']),
    orderNumber: _text(json['orderNumber']),
    status: JobStatus.parse(json['status'] as String?),
    plateNumber: _text(json['plateNumber']),
    vehicleName: _text(json['vehicleName']),
    reportedProblem: _text(json['reportedProblem']),
    estimatedCompletionLabel: _textOrNull(json['estimatedCompletion']),
    estimateApproved: json['estimateApproved'] == true,
    allowedNextStatuses: _strings(json['allowedNextStatuses']),
  );
}

class WorkItem {
  const WorkItem({
    required this.itemId,
    required this.serviceName,
    required this.quantity,
    required this.workStatus,
    this.laborMinutes,
    this.workNotes,
  });

  final int itemId;
  final String serviceName;
  final String quantity;
  final String workStatus;
  final int? laborMinutes;
  final String? workNotes;

  factory WorkItem.fromJson(Map<String, dynamic> json) => WorkItem(
    itemId: _int(json['itemId']),
    serviceName: _text(json['serviceName']),
    quantity: _text(json['quantity'], '1'),
    workStatus: _text(json['workStatus'], 'PLANNED'),
    laborMinutes: json['laborMinutes'] is num
        ? (json['laborMinutes'] as num).toInt()
        : null,
    workNotes: _textOrNull(json['workNotes']),
  );
}

class WorkLogEntry {
  const WorkLogEntry({
    required this.workLogId,
    required this.activityDescription,
    this.diagnosticResult,
    this.createdAtIso,
    this.technicianName,
    this.workStartedAtIso,
    this.workEndedAtIso,
  });

  final int workLogId;
  final String activityDescription;
  final String? diagnosticResult;
  final String? createdAtIso;
  final String? technicianName;
  final String? workStartedAtIso;
  final String? workEndedAtIso;

  factory WorkLogEntry.fromJson(Map<String, dynamic> json) => WorkLogEntry(
    workLogId: _int(json['workLogId']),
    activityDescription: _text(json['activityDescription']),
    diagnosticResult: _textOrNull(json['diagnosticResult']),
    createdAtIso: _textOrNull(json['createdAt']),
    technicianName: _textOrNull(json['technicianName']),
    workStartedAtIso: _textOrNull(json['workStartedAt']),
    workEndedAtIso: _textOrNull(json['workEndedAt']),
  );
}

class TechnicianOrderWork {
  const TechnicianOrderWork({
    required this.serviceOrderId,
    required this.orderNumber,
    required this.status,
    required this.plateNumber,
    required this.vehicleName,
    required this.reportedProblem,
    required this.canEditWork,
    this.estimatedCompletionLabel,
    this.items = const [],
    this.logs = const [],
  });

  final int serviceOrderId;
  final String orderNumber;
  final JobStatus status;
  final String plateNumber;
  final String vehicleName;
  final String reportedProblem;
  final bool canEditWork;
  final String? estimatedCompletionLabel;
  final List<WorkItem> items;
  final List<WorkLogEntry> logs;

  factory TechnicianOrderWork.fromJson(Map<String, dynamic> json) {
    final order = (json['order'] as Map?)?.cast<String, dynamic>() ?? json;
    final items = json['items'];
    final logs = json['workLogs'];
    return TechnicianOrderWork(
      serviceOrderId: _int(order['serviceOrderId']),
      orderNumber: _text(order['orderNumber']),
      status: JobStatus.parse(order['status'] as String?),
      plateNumber: _text(order['plateNumber']),
      vehicleName: _text(order['vehicleName']),
      reportedProblem: _text(order['reportedProblem']),
      canEditWork: order['canEditWork'] == true,
      estimatedCompletionLabel: _textOrNull(order['estimatedCompletion']),
      items: items is List
          ? items
                .whereType<Map>()
                .map((item) => WorkItem.fromJson(item.cast<String, dynamic>()))
                .toList()
          : const [],
      logs: logs is List
          ? logs
                .whereType<Map>()
                .map(
                  (log) => WorkLogEntry.fromJson(log.cast<String, dynamic>()),
                )
                .toList()
          : const [],
    );
  }
}

// ── Service advisor workspace ───────────────────────────────────────────────

class AdvisorOrder {
  const AdvisorOrder({
    required this.serviceOrderId,
    required this.orderNumber,
    required this.status,
    required this.customerName,
    required this.plateNumber,
    required this.vehicleName,
    required this.reportedProblem,
    this.estimateApproved,
    this.estimatedCompletionLabel,
    this.assignedTechnicianName,
    this.assignedTechnicianId,
  });

  final int serviceOrderId;
  final String orderNumber;
  final JobStatus status;
  final String customerName;
  final String plateNumber;
  final String vehicleName;
  final String reportedProblem;
  final bool? estimateApproved;
  final String? estimatedCompletionLabel;
  final String? assignedTechnicianName;
  final int? assignedTechnicianId;

  factory AdvisorOrder.fromJson(Map<String, dynamic> json) {
    final tech = (json['assignedTechnician'] as Map?)?.cast<String, dynamic>();
    return AdvisorOrder(
      serviceOrderId: _int(json['serviceOrderId']),
      orderNumber: _text(json['orderNumber']),
      status: JobStatus.parse(json['status'] as String?),
      customerName: _text(json['customerName']),
      plateNumber: _text(json['plateNumber']),
      vehicleName: _text(json['vehicleName']),
      reportedProblem: _text(json['reportedProblem']),
      estimateApproved: json['estimateApproved'] is bool
          ? json['estimateApproved'] as bool
          : null,
      estimatedCompletionLabel: _textOrNull(json['estimatedCompletion']),
      assignedTechnicianName: tech == null
          ? null
          : _textOrNull(tech['fullName']),
      assignedTechnicianId: tech == null ? null : _int(tech['employeeId']),
    );
  }
}

class TechnicianSummary {
  const TechnicianSummary({
    required this.employeeId,
    required this.fullName,
    required this.username,
  });

  final int employeeId;
  final String fullName;
  final String username;

  factory TechnicianSummary.fromJson(Map<String, dynamic> json) =>
      TechnicianSummary(
        employeeId: _int(json['employeeId']),
        fullName: _text(json['fullName']),
        username: _text(json['username']),
      );
}

class StaffVehicle {
  const StaffVehicle({
    required this.vehicleId,
    required this.plateNumber,
    required this.make,
    required this.model,
    required this.modelYear,
    required this.currentOdometerKm,
    this.vin,
  });

  final int vehicleId;
  final String plateNumber;
  final String make;
  final String model;
  final int modelYear;
  final int currentOdometerKm;
  final String? vin;

  String get displayName => '$modelYear $make $model';

  factory StaffVehicle.fromJson(Map<String, dynamic> json) => StaffVehicle(
    vehicleId: _int(json['vehicleId']),
    plateNumber: _text(json['plateNumber']),
    make: _text(json['make']),
    model: _text(json['model']),
    modelYear: _int(json['modelYear']),
    currentOdometerKm: _int(json['currentOdometerKm']),
    vin: _textOrNull(json['vin']),
  );
}

class StaffCustomer {
  const StaffCustomer({
    required this.customerId,
    required this.fullName,
    required this.phone,
    required this.isActive,
    this.email,
    this.address,
    this.username,
    this.hasLogin = false,
    this.vehicles = const [],
  });

  final int customerId;
  final String fullName;
  final String phone;
  final bool isActive;
  final String? email;
  final String? address;
  final String? username;
  final bool hasLogin;
  final List<StaffVehicle> vehicles;

  factory StaffCustomer.fromJson(Map<String, dynamic> json) {
    final raw = json['vehicles'];
    return StaffCustomer(
      customerId: _int(json['customerId']),
      fullName: _text(json['fullName']),
      phone: _text(json['phone']),
      isActive: json['isActive'] != false,
      email: _textOrNull(json['email']),
      address: _textOrNull(json['address']),
      username: _textOrNull(json['username']),
      hasLogin: json['hasLogin'] == true,
      vehicles: raw is List
          ? raw
                .whereType<Map>()
                .map(
                  (vehicle) =>
                      StaffVehicle.fromJson(vehicle.cast<String, dynamic>()),
                )
                .toList()
          : const [],
    );
  }
}

// ── Spare parts ─────────────────────────────────────────────────────────────

/// A spare part in the workshop store.
class SparePart {
  const SparePart({
    required this.partId,
    required this.partNumber,
    required this.name,
    required this.quantityInStock,
    required this.reorderLevel,
    this.unitPrice,
    this.description,
    this.isActive = true,
  });

  final int partId;
  final String partNumber;
  final String name;
  final int quantityInStock;
  final int reorderLevel;
  final String? unitPrice;
  final String? description;
  final bool isActive;

  bool get isLowStock => quantityInStock <= reorderLevel;

  factory SparePart.fromJson(Map<String, dynamic> json) => SparePart(
    partId: _int(json['partId']),
    partNumber: _text(json['partNumber']),
    name: _text(json['name']),
    quantityInStock: _int(json['quantityInStock']),
    reorderLevel: _int(json['reorderLevel']),
    unitPrice: _textOrNull(json['unitPrice']),
    description: _textOrNull(json['description']),
    isActive: json['isActive'] != false,
  );
}

/// A part asked for on one service order.
class OrderPart {
  const OrderPart({
    required this.partUsageId,
    required this.partId,
    required this.partNumber,
    required this.partName,
    required this.quantityRequested,
    required this.status,
    this.quantityUsed = 0,
    this.currentStock = 0,
    this.notes,
  });

  final int partUsageId;
  final int partId;
  final String partNumber;
  final String partName;
  final int quantityRequested;
  final String status;
  final int quantityUsed;
  final int currentStock;
  final String? notes;

  bool get isWaiting => status == 'UNAVAILABLE' || status == 'REQUESTED';

  factory OrderPart.fromJson(Map<String, dynamic> json) => OrderPart(
    partUsageId: _int(json['partUsageId']),
    partId: _int(json['partId']),
    partNumber: _text(json['partNumber']),
    partName: _text(json['partName']),
    quantityRequested: _int(json['quantityRequested']),
    status: _text(json['status'], 'REQUESTED'),
    quantityUsed: _int(json['quantityUsed']),
    currentStock: _int(json['currentStock']),
    notes: _textOrNull(json['notes']),
  );
}

// ── Admin workspace ─────────────────────────────────────────────────────────

class Employee {
  const Employee({
    required this.employeeId,
    required this.userId,
    required this.username,
    required this.fullName,
    required this.role,
    required this.isActive,
    this.specialty,
    this.phone,
    this.email,
  });

  final int employeeId;
  final int userId;
  final String username;
  final String fullName;
  final UserRole role;
  final bool isActive;
  final String? specialty;
  final String? phone;
  final String? email;

  factory Employee.fromJson(Map<String, dynamic> json) => Employee(
    employeeId: _int(json['employeeId']),
    userId: _int(json['userId']),
    username: _text(json['username']),
    fullName: _text(json['fullName']),
    role: UserRole.parse(json['role'] as String?),
    isActive: json['isActive'] != false,
    specialty: _textOrNull(json['specialty']),
    phone: _textOrNull(json['phone']),
    email: _textOrNull(json['email']),
  );
}

class OverdueOrder {
  const OverdueOrder({
    required this.serviceOrderId,
    required this.orderNumber,
    required this.status,
    required this.customerName,
    required this.vehicleName,
    this.estimatedCompletionLabel,
  });

  final int serviceOrderId;
  final String orderNumber;
  final JobStatus status;
  final String customerName;
  final String vehicleName;
  final String? estimatedCompletionLabel;

  factory OverdueOrder.fromJson(Map<String, dynamic> json) => OverdueOrder(
    serviceOrderId: _int(json['serviceOrderId']),
    orderNumber: _text(json['orderNumber']),
    status: JobStatus.parse(json['status'] as String?),
    customerName: _text(json['customerName']),
    vehicleName: _text(json['vehicleName']),
    estimatedCompletionLabel: _textOrNull(json['estimatedCompletion']),
  );
}

class LowStockPart {
  const LowStockPart({
    required this.partId,
    required this.partNumber,
    required this.name,
    required this.quantityInStock,
    required this.reorderLevel,
  });

  final int partId;
  final String partNumber;
  final String name;
  final int quantityInStock;
  final int reorderLevel;

  factory LowStockPart.fromJson(Map<String, dynamic> json) => LowStockPart(
    partId: _int(json['partId']),
    partNumber: _text(json['partNumber']),
    name: _text(json['name']),
    quantityInStock: _int(json['quantityInStock']),
    reorderLevel: _int(json['reorderLevel']),
  );
}

class AdminOverview {
  const AdminOverview({
    required this.statusCounts,
    required this.overdueOrders,
    required this.lowStockParts,
  });

  final Map<String, int> statusCounts;
  final List<OverdueOrder> overdueOrders;
  final List<LowStockPart> lowStockParts;

  int count(JobStatus status) => statusCounts[status.dbValue] ?? 0;

  int get openOrders =>
      count(JobStatus.pending) +
      count(JobStatus.inService) +
      count(JobStatus.waitingForParts);

  factory AdminOverview.fromJson(Map<String, dynamic> json) {
    final rawCounts = json['statusCounts'];
    final overdue = json['overdueOrders'];
    final lowStock = json['lowStockParts'];
    return AdminOverview(
      statusCounts: rawCounts is Map
          ? rawCounts.map((key, value) => MapEntry('$key', _int(value)))
          : const {},
      overdueOrders: overdue is List
          ? overdue
                .whereType<Map>()
                .map(
                  (item) =>
                      OverdueOrder.fromJson(item.cast<String, dynamic>()),
                )
                .toList()
          : const [],
      lowStockParts: lowStock is List
          ? lowStock
                .whereType<Map>()
                .map(
                  (item) =>
                      LowStockPart.fromJson(item.cast<String, dynamic>()),
                )
                .toList()
          : const [],
    );
  }
}

class CatalogServiceType {
  const CatalogServiceType({
    required this.serviceTypeId,
    required this.name,
    required this.price,
    required this.isActive,
    this.description,
  });

  final int serviceTypeId;
  final String name;
  final String price;
  final bool isActive;
  final String? description;

  factory CatalogServiceType.fromJson(Map<String, dynamic> json) =>
      CatalogServiceType(
        serviceTypeId: _int(json['serviceTypeId']),
        name: _text(json['name']),
        price: _text(json['standardPrice']),
        isActive: json['isActive'] != false,
        description: _textOrNull(json['description']),
      );
}

String _text(Object? value, [String fallback = '']) {
  if (value == null) return fallback;
  final text = value.toString().trim();
  return text.isEmpty ? fallback : text;
}

String? _textOrNull(Object? value) {
  final text = _text(value);
  return text.isEmpty ? null : text;
}

int _int(Object? value) {
  if (value is num) return value.toInt();
  return int.tryParse(_text(value)) ?? 0;
}

List<String> _strings(Object? value) {
  if (value is! List) return const [];
  return value.map((item) => _text(item)).where((item) => item.isNotEmpty).toList();
}

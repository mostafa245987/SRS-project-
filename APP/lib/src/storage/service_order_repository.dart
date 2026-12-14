import 'dart:convert';

import 'package:http/http.dart' as http;

import '../utils/app_enums.dart';
import 'admin_section.dart';
import 'api_config.dart';
import 'mock_customer_home_data.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode, this.code});
  final String message;
  final int? statusCode;
  final String? code;

  bool get isStaleEstimate => statusCode == 409 && code == 'STALE_ESTIMATE';
  bool get isEstimateNotApproved =>
      statusCode == 409 && code == 'ESTIMATE_NOT_APPROVED';
  bool get isLegacyResolutionBlocked =>
      statusCode == 409 && code == 'LEGACY_ITEM_RESOLUTION_BLOCKED';

  @override
  String toString() => message;
}

class TechnicianOption {
  const TechnicianOption({
    required this.employeeId,
    required this.userId,
    required this.username,
    required this.fullName,
  });

  final int employeeId;
  final int userId;
  final String username;
  final String fullName;
}

class AssignedTechnicianInfo {
  const AssignedTechnicianInfo({
    required this.employeeId,
    required this.fullName,
    this.username,
    this.assignedAtLabel,
  });

  final int employeeId;
  final String fullName;
  final String? username;
  final String? assignedAtLabel;
}

class TechnicianOrderSummary {
  const TechnicianOrderSummary({
    required this.serviceOrderId,
    required this.orderNumber,
    required this.status,
    required this.plateNumber,
    required this.vehicleName,
    required this.reportedProblem,
    required this.allowedNextStatuses,
    this.estimateApproved = false,
    this.estimatedCompletionLabel,
  });

  final int serviceOrderId;
  final String orderNumber;
  final JobStatus status;
  final String plateNumber;
  final String vehicleName;
  final String reportedProblem;
  final List<String> allowedNextStatuses;
  final bool estimateApproved;
  final String? estimatedCompletionLabel;

  bool get canStartService => allowedNextStatuses.contains('IN_SERVICE');
}

class TechnicianChecklistItem {
  const TechnicianChecklistItem({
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
  final String workStatus; // 'PLANNED', 'IN_PROGRESS', 'DONE', 'CANCELLED'
  final int? laborMinutes;
  final String? workNotes;
}

class TechnicianWorkLog {
  const TechnicianWorkLog({
    required this.workLogId,
    required this.activityDescription,
    required this.technicianName,
    this.diagnosticResult,
    this.createdAtLabel,
  });

  final int workLogId;
  final String activityDescription;
  final String? diagnosticResult;
  final String? createdAtLabel;
  final String technicianName;
}

class TechnicianOrderWorkDetails {
  const TechnicianOrderWorkDetails({
    required this.serviceOrderId,
    required this.orderNumber,
    required this.status,
    required this.plateNumber,
    required this.vehicleName,
    required this.reportedProblem,
    required this.canEditWork,
    required this.items,
    required this.workLogs,
    this.estimatedCompletionLabel,
  });

  final int serviceOrderId;
  final String orderNumber;
  final JobStatus status;
  final String plateNumber;
  final String vehicleName;
  final String reportedProblem;
  final String? estimatedCompletionLabel;
  final bool canEditWork;
  final List<TechnicianChecklistItem> items;
  final List<TechnicianWorkLog> workLogs;
}

class SparePartOption {
  const SparePartOption({
    required this.partId,
    required this.partNumber,
    required this.name,
    required this.quantityInStock,
    required this.reorderLevel,
    this.unitPrice,
  });

  final int partId;
  final String partNumber;
  final String name;
  final int quantityInStock;
  final int reorderLevel;
  final String? unitPrice;
}

class OrderPartUsage {
  const OrderPartUsage({
    required this.partUsageId,
    required this.serviceOrderId,
    required this.partId,
    required this.partNumber,
    required this.partName,
    required this.quantityRequested,
    required this.quantityUsed,
    required this.status,
    required this.currentStock,
    this.notes,
    this.unitPriceCharged,
  });

  final int partUsageId;
  final int serviceOrderId;
  final int partId;
  final String partNumber;
  final String partName;
  final int quantityRequested;
  final int quantityUsed;
  final String status; // REQUESTED, AVAILABLE, UNAVAILABLE, USED, CANCELLED
  final int currentStock;
  final String? notes;
  final String? unitPriceCharged;
}

class AdvisorVehicleOption {
  factory AdvisorVehicleOption.fromJson(Map<String, dynamic> v) =>
      AdvisorVehicleOption(
        vehicleId: (v['vehicleId'] as num).toInt(),
        plateNumber: v['plateNumber'] as String,
        make: v['make'] as String,
        model: v['model'] as String,
        modelYear: (v['modelYear'] as num).toInt(),
        currentOdometerKm: (v['currentOdometerKm'] as num).toInt(),
      );

  const AdvisorVehicleOption({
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

  String get displayLabel => '$modelYear $make $model • $plateNumber';
}

class AdvisorCustomerOption {
  factory AdvisorCustomerOption.fromJson(Map<String, dynamic> map) =>
      AdvisorCustomerOption(
        customerId: (map['customerId'] as num).toInt(),
        fullName: map['fullName'] as String,
        phone: map['phone'] as String?,
        email: map['email'] as String?,
        address: map['address'] as String?,
        username: map['username'] as String?,
        isActive: map['isActive'] != false,
        hasLogin: map['hasLogin'] == true || map['username'] != null,
        vehicles: (map['vehicles'] as List)
            .cast<Map<String, dynamic>>()
            .where((v) => v['isActive'] != false)
            .map(AdvisorVehicleOption.fromJson)
            .toList(),
      );

  const AdvisorCustomerOption({
    required this.customerId,
    required this.fullName,
    required this.vehicles,
    this.username,
    this.phone,
    this.email,
    this.address,
    this.isActive = true,
    this.hasLogin = false,
  });

  final int customerId;
  final String fullName;
  final String? username;
  final bool isActive;
  final String? phone, email, address;
  final bool hasLogin;
  final List<AdvisorVehicleOption> vehicles;

  bool get canActivate => isActive && !hasLogin && username == null;
}

class AdvisorOrderSummary {
  const AdvisorOrderSummary({
    required this.serviceOrderId,
    required this.orderNumber,
    required this.status,
    required this.customerName,
    required this.plateNumber,
    required this.vehicleName,
    required this.odometerInKm,
    required this.reportedProblem,
    this.estimateApproved,
    this.estimatedCompletionIso,
    this.estimatedCompletionLabel,
    this.assignedTechnician,
    this.finalCost,
    this.deliveredAtLabel,
    this.deliveredTo,
    this.invoiceSummary,
  });

  final int serviceOrderId;
  final String orderNumber;
  final JobStatus status;
  final String customerName;
  final String plateNumber;
  final String vehicleName;
  final int odometerInKm;
  final String reportedProblem;
  final bool? estimateApproved;
  final String? estimatedCompletionIso;
  final String? estimatedCompletionLabel;
  final AssignedTechnicianInfo? assignedTechnician;
  final String? finalCost;
  final String? deliveredAtLabel;
  final String? deliveredTo;
  final InvoiceSummary? invoiceSummary;

  bool get canEditEta =>
      status != JobStatus.delivered && status != JobStatus.cancelled;
  bool get canEditEstimate => status == JobStatus.pending;
  bool get canAssignTechnician => status == JobStatus.pending;
  bool get canAccessInvoiceHandover =>
      status == JobStatus.completed || status == JobStatus.delivered;
}

class InvoiceSummary {
  const InvoiceSummary({
    required this.invoiceId,
    required this.invoiceNumber,
    required this.paymentStatus,
    required this.totalAmount,
  });

  final int invoiceId;
  final String invoiceNumber;
  final String paymentStatus; // 'UNPAID' or 'PAID'
  final String totalAmount;
}

class InvoiceLineItem {
  const InvoiceLineItem({
    required this.lineType,
    required this.description,
    this.partNumber,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
  });

  final String lineType; // 'SERVICE' or 'PART'
  final String description;
  final String? partNumber;
  final String quantity;
  final String unitPrice;
  final String lineTotal;
}

class InvoicePaymentRecord {
  const InvoicePaymentRecord({
    required this.paymentId,
    required this.amount,
    required this.paymentMethod,
    required this.paymentStatus,
    this.paymentDateLabel,
    this.transactionReference,
    this.notes,
  });

  final int paymentId;
  final String amount;
  final String paymentMethod;
  final String paymentStatus;
  final String? paymentDateLabel;
  final String? transactionReference;
  final String? notes;
}

class ServiceInvoiceDetails {
  const ServiceInvoiceDetails({
    required this.invoiceId,
    required this.invoiceNumber,
    required this.serviceOrderId,
    required this.orderNumber,
    required this.orderStatus,
    required this.currency,
    this.issuedAtLabel,
    required this.servicesTotal,
    required this.partsTotal,
    required this.discount,
    required this.totalAmount,
    required this.amountPaid,
    required this.remainingBalance,
    required this.paymentStatus,
    this.paidAtLabel,
    required this.noPaymentDue,
    this.deliveredAtLabel,
    this.deliveredTo,
    required this.lines,
    required this.payments,
    this.notes,
  });

  final int invoiceId;
  final String invoiceNumber;
  final int serviceOrderId;
  final String orderNumber;
  final JobStatus orderStatus;
  final String currency;
  final String? issuedAtLabel;
  final String servicesTotal;
  final String partsTotal;
  final String discount;
  final String totalAmount;
  final String amountPaid;
  final String remainingBalance;
  final String paymentStatus; // 'UNPAID' or 'PAID'
  final String? paidAtLabel;
  final bool noPaymentDue;
  final String? deliveredAtLabel;
  final String? deliveredTo;
  final List<InvoiceLineItem> lines;
  final List<InvoicePaymentRecord> payments;
  final String? notes;

  bool get isPaid => paymentStatus == 'PAID';
  bool get isDelivered => orderStatus == JobStatus.delivered;
}

class PaymentRecordResult {
  const PaymentRecordResult({
    required this.replayed,
    required this.paymentId,
    required this.invoice,
  });

  final bool replayed;
  final int paymentId;
  final ServiceInvoiceDetails invoice;
}

class DeliveryHandoverResult {
  const DeliveryHandoverResult({
    required this.replayed,
    required this.serviceOrderId,
    required this.orderNumber,
    required this.status,
    this.deliveredAtLabel,
    this.deliveredTo,
    this.invoice,
  });

  final bool replayed;
  final int serviceOrderId;
  final String orderNumber;
  final JobStatus status;
  final String? deliveredAtLabel;
  final String? deliveredTo;
  final ServiceInvoiceDetails? invoice;
}

class ServiceTypeOption {
  const ServiceTypeOption({
    required this.serviceTypeId,
    required this.name,
    required this.standardPriceCents,
    required this.standardPrice,
    this.description,
  });

  final int serviceTypeId;
  final String name;
  final String? description;
  final int standardPriceCents;
  final String standardPrice;
}

class EstimateLineItem {
  const EstimateLineItem({
    required this.lineType,
    this.serviceTypeId,
    this.serviceOrderItemId,
    required this.description,
    required this.quantity,
    required this.unitPriceCents,
    required this.unitPrice,
    required this.lineTotalCents,
    required this.lineTotal,
  });

  final String lineType; // 'SERVICE' or 'PART'
  final int? serviceTypeId;
  final int? serviceOrderItemId;
  final String description;
  final String quantity;
  final int unitPriceCents;
  final String unitPrice;
  final int lineTotalCents;
  final String lineTotal;
}

class EstimateDecisionRecord {
  const EstimateDecisionRecord({
    required this.decisionId,
    required this.revisionId,
    required this.versionNumber,
    required this.decision,
    required this.decidedByRole,
    this.decisionNote,
    this.decidedAtLabel,
  });

  final int decisionId;
  final int revisionId;
  final int versionNumber;
  final String decision; // 'APPROVED' or 'DECLINED'
  final String decidedByRole;
  final String? decisionNote;
  final String? decidedAtLabel;
}

class ServiceOrderEstimate {
  const ServiceOrderEstimate({
    required this.revisionId,
    required this.versionNumber,
    required this.versionHash,
    required this.currency,
    required this.servicesSubtotalCents,
    required this.partsSubtotalCents,
    required this.totalCents,
    required this.servicesSubtotal,
    required this.partsSubtotal,
    required this.total,
    required this.items,
    required this.decisionHistory,
    this.customerNotes,
    this.createdAtLabel,
    this.currentDecision,
    this.editable = true,
    this.editBlockedCode,
    this.editBlockedReason,
  });

  final int revisionId;
  final int versionNumber;
  final String versionHash;
  final String currency;
  final int servicesSubtotalCents;
  final int partsSubtotalCents;
  final int totalCents;
  final String servicesSubtotal;
  final String partsSubtotal;
  final String total;
  final String? customerNotes;
  final List<EstimateLineItem> items;
  final String? createdAtLabel;
  final EstimateDecisionRecord? currentDecision;
  final List<EstimateDecisionRecord> decisionHistory;
  final bool editable;
  final String? editBlockedCode;
  final String? editBlockedReason;
}

class ServiceOrderDetails {
  const ServiceOrderDetails({
    required this.serviceOrderId,
    required this.orderNumber,
    required this.status,
    required this.statusSummary,
    required this.vehicle,
    this.estimatedCompletionLabel,
    this.waitingReasonLabel,
    this.cancellationReason,
    this.estimate,
  });

  final int serviceOrderId;
  final String orderNumber;
  final JobStatus status;
  final String statusSummary;
  final DemoVehicleSummary vehicle;
  final String? estimatedCompletionLabel;
  final String? waitingReasonLabel;
  final String? cancellationReason;
  final ServiceOrderEstimate? estimate;
}

/// Live HTTP repository backed by the local Node/Express + MySQL API.
class ServiceOrderRepository {
  ServiceOrderRepository({
    http.Client? client,
    this.baseUrl,
    this.serviceCenterOffset = ApiConfig.serviceCenterUtcOffset,
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final String? baseUrl;
  final Duration serviceCenterOffset;

  String get _resolvedBaseUrl => baseUrl ?? ApiConfig.baseUrl;

  static JobStatus parseStatus(String value) {
    return JobStatus.values.firstWhere(
      (s) => s.dbValue == value,
      orElse: () => JobStatus.pending,
    );
  }

  /// Converts a wall-clock date/time entered in the service center's configured
  /// time zone into a UTC ISO-8601 string (`...Z`) for API submission.
  static String toServiceCenterUtcIso({
    required int year,
    required int month,
    required int day,
    required int hour,
    required int minute,
    Duration serviceCenterOffset = ApiConfig.serviceCenterUtcOffset,
  }) {
    final wallClockAsUtc = DateTime.utc(year, month, day, hour, minute);
    final actualUtc = wallClockAsUtc.subtract(serviceCenterOffset);
    return actualUtc.toIso8601String();
  }

  /// Formats a UTC ISO-8601 timestamp into a crisp pickup label in the
  /// **service center's configured time zone** (never the device OS time zone),
  /// making formatting deterministic across machines in any time zone.
  static String? formatPickupEstimate(
    String? isoString, {
    DateTime? nowUtc,
    Duration serviceCenterOffset = ApiConfig.serviceCenterUtcOffset,
  }) {
    if (isoString == null || isoString.trim().isEmpty) {
      return null;
    }
    final parsed = DateTime.tryParse(isoString);
    if (parsed == null) return null;

    final centerDt = parsed.toUtc().add(serviceCenterOffset);
    final centerNow = (nowUtc ?? DateTime.now().toUtc()).toUtc().add(
      serviceCenterOffset,
    );

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hour24 = centerDt.hour;
    final period = hour24 >= 12 ? 'PM' : 'AM';
    final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    final minute = centerDt.minute.toString().padLeft(2, '0');

    final isToday =
        centerDt.year == centerNow.year &&
        centerDt.month == centerNow.month &&
        centerDt.day == centerNow.day;
    final datePart = isToday
        ? 'Today'
        : '${months[centerDt.month - 1]} ${centerDt.day}';
    return '$datePart, $hour12:$minute $period';
  }

  Future<CustomerHomeDemoState> fetchCustomerHome({
    required String token,
    DateTime? nowUtc,
  }) async {
    final uri = Uri.parse('$_resolvedBaseUrl/api/v1/customer/home');
    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException(
        'Unable to reach the AutoCare server. Check that SERVER is running and try again.',
      );
    }

    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to load Customer Home.',
        statusCode: response.statusCode,
      );
    }

    final vehicleJson = body['vehicle'] as Map<String, dynamic>?;
    final vehicle = vehicleJson == null
        ? null
        : DemoVehicleSummary(
            plateNumber: vehicleJson['plateNumber'] as String,
            make: vehicleJson['make'] as String,
            model: vehicleJson['model'] as String,
            modelYear: (vehicleJson['modelYear'] as num).toInt(),
            currentOdometerKm: (vehicleJson['currentOdometerKm'] as num)
                .toInt(),
            // Use the local studio-lit 3D render for the 2022 Toyota Corolla;
            // other vehicles gracefully fall back to the matte painter car.
            imageAssetPath:
                (vehicleJson['make'] == 'Toyota' &&
                    vehicleJson['model'] == 'Corolla')
                ? 'assets/images/corolla_2022_silver_pedestal.png'
                : null,
          );

    final orderJson = body['activeOrder'] as Map<String, dynamic>?;
    final activeOrder = orderJson == null
        ? null
        : DemoActiveServiceOrder(
            serviceOrderId: (orderJson['serviceOrderId'] as num?)?.toInt(),
            orderNumber: orderJson['orderNumber'] as String,
            status: parseStatus(orderJson['status'] as String),
            reportedProblem: '',
            technicianUpdate: orderJson['statusSummary'] as String,
            estimatedCompletionLabel: formatPickupEstimate(
              orderJson['estimatedCompletion'] as String?,
              nowUtc: nowUtc,
              serviceCenterOffset: serviceCenterOffset,
            ),
            waitingPartNote: orderJson['waitingReasonLabel'] as String?,
            cancellationReason: orderJson['cancellationReason'] as String?,
          );

    final apptJson = body['upcomingAppointment'] as Map<String, dynamic>?;
    final upcomingAppointment = apptJson == null
        ? null
        : DemoUpcomingAppointment(
            appointmentNumber: apptJson['appointmentNumber'] as String,
            requestedDateTimeLabel:
                formatPickupEstimate(
                  apptJson['requestedDateTime'] as String?,
                  nowUtc: nowUtc,
                  serviceCenterOffset: serviceCenterOffset,
                ) ??
                'Scheduled',
            requestedServices: (apptJson['requestedServices'] as List<dynamic>)
                .map((e) => e.toString())
                .toList(),
            problemDescription: '',
          );

    return CustomerHomeDemoState(
      scenario: CustomerHomeScenario.activeWithEta,
      isLoading: false,
      vehicle: vehicle,
      activeOrder: activeOrder,
      upcomingAppointment: upcomingAppointment,
    );
  }

  Future<List<TechnicianOrderSummary>> fetchTechnicianOrders({
    required String token,
  }) async {
    final uri = Uri.parse('$_resolvedBaseUrl/api/v1/technician/orders');
    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException(
        'Unable to reach the AutoCare server. Check that SERVER is running.',
      );
    }

    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to load assigned orders.',
        statusCode: response.statusCode,
      );
    }

    final list = body['orders'] as List<dynamic>;
    return list
        .map((raw) => _parseTechOrder(raw as Map<String, dynamic>))
        .toList();
  }

  /// Phase 1 write operation: strictly PENDING -> IN_SERVICE.
  Future<TechnicianOrderSummary> startServiceOrder({
    required String token,
    required int serviceOrderId,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/service-orders/$serviceOrderId/status',
    );
    final http.Response response;
    try {
      response = await _client
          .patch(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'newStatus': 'IN_SERVICE'}),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException(
        'Unable to reach the AutoCare server to update the order.',
      );
    }

    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Unable to start service order.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }

    return _parseTechOrder(body);
  }

  /// Phase 2C (FR-08): List active technicians for advisor assignment picker.
  Future<List<TechnicianOption>> fetchActiveTechnicians({
    required String token,
  }) async {
    final uri = Uri.parse('$_resolvedBaseUrl/api/v1/advisor/technicians');
    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException(
        'Unable to reach the AutoCare server for technicians.',
      );
    }

    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to load technicians.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }

    final list = body['technicians'] as List<dynamic>;
    return list.map((raw) {
      final m = raw as Map<String, dynamic>;
      return TechnicianOption(
        employeeId: (m['employeeId'] as num).toInt(),
        userId: (m['userId'] as num).toInt(),
        username: m['username'] as String,
        fullName: m['fullName'] as String,
      );
    }).toList();
  }

  /// Phase 2C (FR-08): Assign or reassign an active technician to a PENDING order.
  Future<AdvisorOrderSummary> assignTechnician({
    required String token,
    required int serviceOrderId,
    required int technicianId,
    String? notes,
    DateTime? nowUtc,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/service-orders/$serviceOrderId/assignment',
    );
    final http.Response response;
    try {
      response = await _client
          .put(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'technicianId': technicianId, 'notes': ?notes}),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException(
        'Unable to reach the AutoCare server to assign technician.',
      );
    }

    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to assign technician.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }

    return _parseAdvisorOrder(body, nowUtc: nowUtc);
  }

  Future<List<AdvisorCustomerOption>> fetchAdvisorIntakeOptions({
    required String token,
  }) async {
    final uri = Uri.parse('$_resolvedBaseUrl/api/v1/advisor/intake-options');
    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException(
        'Unable to reach the AutoCare server for intake options.',
      );
    }

    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to load customers and vehicles.',
        statusCode: response.statusCode,
      );
    }

    final customers = body['customers'] as List<dynamic>;
    return customers.map((raw) {
      final map = raw as Map<String, dynamic>;
      return AdvisorCustomerOption.fromJson(map);
    }).toList();
  }

  Future<List<AdvisorOrderSummary>> fetchAdvisorOrders({
    required String token,
    DateTime? nowUtc,
  }) async {
    final uri = Uri.parse('$_resolvedBaseUrl/api/v1/advisor/orders');
    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException(
        'Unable to reach the AutoCare server for advisor orders.',
      );
    }

    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to load service orders.',
        statusCode: response.statusCode,
      );
    }

    final list = body['orders'] as List<dynamic>;
    return list
        .map(
          (raw) =>
              _parseAdvisorOrder(raw as Map<String, dynamic>, nowUtc: nowUtc),
        )
        .toList();
  }

  Future<AdvisorOrderSummary> createServiceOrder({
    required String token,
    required int customerId,
    required int vehicleId,
    required int odometerInKm,
    required String reportedProblem,
    String? inspectionFindings,
    String? estimatedCompletionUtcIso,
    required String idempotencyKey,
    DateTime? nowUtc,
  }) async {
    final uri = Uri.parse('$_resolvedBaseUrl/api/v1/service-orders');
    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
              'Idempotency-Key': idempotencyKey,
            },
            body: jsonEncode({
              'customerId': customerId,
              'vehicleId': vehicleId,
              'odometerInKm': odometerInKm,
              'reportedProblem': reportedProblem.trim(),
              if (inspectionFindings != null &&
                  inspectionFindings.trim().isNotEmpty)
                'inspectionFindings': inspectionFindings.trim(),
              'estimatedCompletion': ?estimatedCompletionUtcIso,
            }),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException(
        'Unable to reach the AutoCare server to create the service order.',
      );
    }

    final body = _decodeJsonMap(response);
    if (response.statusCode != 201 && response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to create service order.',
        statusCode: response.statusCode,
      );
    }

    return _parseAdvisorOrder(body, nowUtc: nowUtc);
  }

  Future<AdvisorOrderSummary> updateEstimatedCompletion({
    required String token,
    required int serviceOrderId,
    required String? estimatedCompletionUtcIso,
    DateTime? nowUtc,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/service-orders/$serviceOrderId/estimated-completion',
    );
    final http.Response response;
    try {
      response = await _client
          .patch(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'estimatedCompletion': estimatedCompletionUtcIso,
            }),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException(
        'Unable to reach the AutoCare server to update pickup estimate.',
      );
    }

    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to update pickup estimate.',
        statusCode: response.statusCode,
      );
    }

    return _parseAdvisorOrder(body, nowUtc: nowUtc);
  }

  TechnicianOrderSummary _parseTechOrder(Map<String, dynamic> json) {
    final allowed = (json['allowedNextStatuses'] as List<dynamic>)
        .map((e) => e.toString())
        .toList();
    return TechnicianOrderSummary(
      serviceOrderId: (json['serviceOrderId'] as num).toInt(),
      orderNumber: json['orderNumber'] as String,
      status: parseStatus(json['status'] as String),
      plateNumber: json['plateNumber'] as String,
      vehicleName: json['vehicleName'] as String,
      reportedProblem: (json['reportedProblem'] as String?) ?? '',
      allowedNextStatuses: allowed,
      estimateApproved:
          (json['estimateApproved'] as bool?) ?? allowed.contains('IN_SERVICE'),
      estimatedCompletionLabel: formatPickupEstimate(
        json['estimatedCompletion'] as String?,
        serviceCenterOffset: serviceCenterOffset,
      ),
    );
  }

  AdvisorOrderSummary _parseAdvisorOrder(
    Map<String, dynamic> json, {
    DateTime? nowUtc,
  }) {
    final iso = json['estimatedCompletion'] as String?;
    final techJson = json['assignedTechnician'] as Map<String, dynamic>?;
    final invJson = json['invoiceSummary'] as Map<String, dynamic>?;
    return AdvisorOrderSummary(
      serviceOrderId: (json['serviceOrderId'] as num).toInt(),
      orderNumber: json['orderNumber'] as String,
      status: parseStatus(json['status'] as String),
      customerName: json['customerName'] as String,
      plateNumber: json['plateNumber'] as String,
      vehicleName: json['vehicleName'] as String,
      odometerInKm: (json['odometerInKm'] as num).toInt(),
      reportedProblem: (json['reportedProblem'] as String?) ?? '',
      estimateApproved: json['estimateApproved'] as bool?,
      estimatedCompletionIso: iso,
      estimatedCompletionLabel: formatPickupEstimate(
        iso,
        nowUtc: nowUtc,
        serviceCenterOffset: serviceCenterOffset,
      ),
      finalCost: json['finalCost'] as String?,
      deliveredAtLabel: formatPickupEstimate(
        json['deliveredAt'] as String?,
        nowUtc: nowUtc,
        serviceCenterOffset: serviceCenterOffset,
      ),
      deliveredTo: json['deliveredTo'] as String?,
      invoiceSummary: invJson == null
          ? null
          : InvoiceSummary(
              invoiceId: (invJson['invoiceId'] as num).toInt(),
              invoiceNumber: invJson['invoiceNumber'] as String,
              paymentStatus: invJson['paymentStatus'] as String,
              totalAmount: invJson['totalAmount'] as String,
            ),
      assignedTechnician: techJson == null
          ? null
          : AssignedTechnicianInfo(
              employeeId: (techJson['employeeId'] as num).toInt(),
              fullName: techJson['fullName'] as String,
              username: techJson['username'] as String?,
              assignedAtLabel: formatPickupEstimate(
                techJson['assignedAt'] as String?,
                nowUtc: nowUtc,
                serviceCenterOffset: serviceCenterOffset,
              ),
            ),
    );
  }

  /// Formats an exact decimal string (e.g. "1250.50") with currency code and
  /// thousands separators (e.g. "EGP 1,250.50").
  static String formatCurrency(String decimalAmount, String currency) {
    final parts = decimalAmount.split('.');
    final intDigits = parts[0];
    final frac = parts.length > 1 ? parts[1].padRight(2, '0') : '00';
    final buf = StringBuffer();
    for (int i = 0; i < intDigits.length; i++) {
      final remaining = intDigits.length - i;
      buf.write(intDigits[i]);
      if (remaining > 1 && remaining % 3 == 1) {
        buf.write(',');
      }
    }
    return '$currency ${buf.toString()}.$frac';
  }

  Future<({String currency, List<ServiceTypeOption> serviceTypes})>
  fetchServiceTypes({required String token}) async {
    final uri = Uri.parse('$_resolvedBaseUrl/api/v1/advisor/service-types');
    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException(
        'Unable to reach the AutoCare server for service catalogue.',
      );
    }
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to load service types.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    final list = body['serviceTypes'] as List<dynamic>;
    return (
      currency: (body['currency'] as String?) ?? 'EGP',
      serviceTypes: list.map((raw) {
        final m = raw as Map<String, dynamic>;
        return ServiceTypeOption(
          serviceTypeId: (m['serviceTypeId'] as num).toInt(),
          name: m['name'] as String,
          description: m['description'] as String?,
          standardPriceCents: (m['standardPriceCents'] as num).toInt(),
          standardPrice: m['standardPrice'] as String,
        );
      }).toList(),
    );
  }

  Future<ServiceOrderDetails> fetchServiceOrderDetails({
    required String token,
    required int serviceOrderId,
    DateTime? nowUtc,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/service-orders/$serviceOrderId/details',
    );
    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException(
        'Unable to reach the AutoCare server for service details.',
      );
    }
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to load service details.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    final order = body['order'] as Map<String, dynamic>;
    final v = order['vehicle'] as Map<String, dynamic>;
    final estJson = body['estimate'] as Map<String, dynamic>?;
    return ServiceOrderDetails(
      serviceOrderId: (order['serviceOrderId'] as num).toInt(),
      orderNumber: order['orderNumber'] as String,
      status: parseStatus(order['status'] as String),
      statusSummary: order['statusSummary'] as String,
      estimatedCompletionLabel: formatPickupEstimate(
        order['estimatedCompletion'] as String?,
        nowUtc: nowUtc,
        serviceCenterOffset: serviceCenterOffset,
      ),
      waitingReasonLabel: order['waitingReasonLabel'] as String?,
      cancellationReason: order['cancellationReason'] as String?,
      vehicle: DemoVehicleSummary(
        plateNumber: v['plateNumber'] as String,
        make: v['make'] as String,
        model: v['model'] as String,
        modelYear: (v['modelYear'] as num).toInt(),
        currentOdometerKm: (v['currentOdometerKm'] as num).toInt(),
      ),
      estimate: estJson == null
          ? null
          : _parseEstimate(estJson, nowUtc: nowUtc),
    );
  }

  Future<ServiceOrderEstimate> publishEstimate({
    required String token,
    required int serviceOrderId,
    required int expectedVersionNumber,
    required String? expectedVersionHash,
    required List<Map<String, dynamic>> items,
    String? customerNotes,
    DateTime? nowUtc,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/service-orders/$serviceOrderId/estimate',
    );
    final http.Response response;
    try {
      response = await _client
          .put(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'expectedVersionNumber': expectedVersionNumber,
              'expectedVersionHash': expectedVersionHash,
              'customerNotes': customerNotes,
              'items': items,
            }),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException(
        'Unable to reach the AutoCare server to save estimate.',
      );
    }
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to publish estimate.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    return _parseEstimate(
      body['estimate'] as Map<String, dynamic>,
      nowUtc: nowUtc,
    );
  }

  Future<ServiceOrderEstimate> submitEstimateDecision({
    required String token,
    required int serviceOrderId,
    required int versionNumber,
    required String versionHash,
    required String decision,
    String? decisionNote,
    DateTime? nowUtc,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/service-orders/$serviceOrderId/estimate/decision',
    );
    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'versionNumber': versionNumber,
              'versionHash': versionHash,
              'decision': decision,
              'decisionNote': ?decisionNote,
            }),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException(
        'Unable to reach the AutoCare server to submit your decision.',
      );
    }
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to submit decision.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    return _parseEstimate(
      body['estimate'] as Map<String, dynamic>,
      nowUtc: nowUtc,
    );
  }

  ServiceOrderEstimate _parseEstimate(
    Map<String, dynamic> json, {
    DateTime? nowUtc,
  }) {
    final rawItems = json['items'] as List<dynamic>;
    final rawHistory = (json['decisionHistory'] as List<dynamic>?) ?? const [];
    final currentDecJson = json['currentDecision'] as Map<String, dynamic>?;

    EstimateDecisionRecord parseDec(Map<String, dynamic> d) {
      return EstimateDecisionRecord(
        decisionId: (d['decisionId'] as num).toInt(),
        revisionId: (d['revisionId'] as num).toInt(),
        versionNumber: (d['versionNumber'] as num).toInt(),
        decision: d['decision'] as String,
        decidedByRole: d['decidedByRole'] as String,
        decisionNote: d['decisionNote'] as String?,
        decidedAtLabel: formatPickupEstimate(
          d['decidedAt'] as String?,
          nowUtc: nowUtc,
          serviceCenterOffset: serviceCenterOffset,
        ),
      );
    }

    return ServiceOrderEstimate(
      revisionId: (json['revisionId'] as num).toInt(),
      versionNumber: (json['versionNumber'] as num).toInt(),
      versionHash: json['versionHash'] as String,
      currency: json['currency'] as String,
      servicesSubtotalCents: (json['servicesSubtotalCents'] as num).toInt(),
      partsSubtotalCents: (json['partsSubtotalCents'] as num).toInt(),
      totalCents: (json['totalCents'] as num).toInt(),
      servicesSubtotal: json['servicesSubtotal'] as String,
      partsSubtotal: json['partsSubtotal'] as String,
      total: json['total'] as String,
      customerNotes: json['customerNotes'] as String?,
      createdAtLabel: formatPickupEstimate(
        json['createdAt'] as String?,
        nowUtc: nowUtc,
        serviceCenterOffset: serviceCenterOffset,
      ),
      items: rawItems.map((r) {
        final m = r as Map<String, dynamic>;
        return EstimateLineItem(
          lineType: m['lineType'] as String,
          serviceTypeId: (m['serviceTypeId'] as num?)?.toInt(),
          serviceOrderItemId: (m['serviceOrderItemId'] as num?)?.toInt(),
          description: m['description'] as String,
          quantity: m['quantity'] as String,
          unitPriceCents: (m['unitPriceCents'] as num).toInt(),
          unitPrice: m['unitPrice'] as String,
          lineTotalCents: (m['lineTotalCents'] as num).toInt(),
          lineTotal: m['lineTotal'] as String,
        );
      }).toList(),
      currentDecision: currentDecJson == null ? null : parseDec(currentDecJson),
      decisionHistory: rawHistory
          .map((d) => parseDec(d as Map<String, dynamic>))
          .toList(),
      editable: (json['editable'] as bool?) ?? true,
      editBlockedCode: json['editBlockedCode'] as String?,
      editBlockedReason: json['editBlockedReason'] as String?,
    );
  }

  /// Phase 3A (FR-09): Fetch technician work details (checklist + work logs, zero prices).
  Future<TechnicianOrderWorkDetails> fetchTechnicianOrderWork({
    required String token,
    required int serviceOrderId,
    DateTime? nowUtc,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/technician/orders/$serviceOrderId/work',
    );
    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException(
        'Unable to reach the AutoCare server for technician work details.',
      );
    }

    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to load work details.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }

    final order = body['order'] as Map<String, dynamic>;
    final rawItems = body['items'] as List<dynamic>;
    final rawLogs = body['workLogs'] as List<dynamic>;

    return TechnicianOrderWorkDetails(
      serviceOrderId: (order['serviceOrderId'] as num).toInt(),
      orderNumber: order['orderNumber'] as String,
      status: parseStatus(order['status'] as String),
      plateNumber: order['plateNumber'] as String,
      vehicleName: order['vehicleName'] as String,
      reportedProblem: (order['reportedProblem'] as String?) ?? '',
      estimatedCompletionLabel: formatPickupEstimate(
        order['estimatedCompletion'] as String?,
        nowUtc: nowUtc,
        serviceCenterOffset: serviceCenterOffset,
      ),
      canEditWork: (order['canEditWork'] as bool?) ?? false,
      items: rawItems
          .map((r) => _parseChecklistItem(r as Map<String, dynamic>))
          .toList(),
      workLogs: rawLogs
          .map((r) => _parseWorkLog(r as Map<String, dynamic>, nowUtc: nowUtc))
          .toList(),
    );
  }

  /// Phase 3A (FR-09): Partial PATCH on a checklist item.
  /// Only includes explicitly supplied fields so omitted fields retain DB values.
  Future<TechnicianChecklistItem> updateChecklistItem({
    required String token,
    required int serviceOrderId,
    required int itemId,
    String? workStatus,
    bool includeLaborMinutes = false,
    int? laborMinutes,
    bool includeWorkNotes = false,
    String? workNotes,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/technician/orders/$serviceOrderId/items/$itemId',
    );
    final payload = <String, dynamic>{
      'workStatus': ?workStatus,
      if (includeLaborMinutes) 'laborMinutes': laborMinutes,
      if (includeWorkNotes) 'workNotes': workNotes,
    };

    final http.Response response;
    try {
      response = await _client
          .patch(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException(
        'Unable to reach the AutoCare server to update checklist item.',
      );
    }

    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to update checklist item.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }

    return _parseChecklistItem(body['item'] as Map<String, dynamic>);
  }

  /// Phase 3A (FR-09): Append an order-level technician work log.
  Future<TechnicianWorkLog> addWorkLog({
    required String token,
    required int serviceOrderId,
    required String activityDescription,
    String? diagnosticResult,
    DateTime? nowUtc,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/technician/orders/$serviceOrderId/work-logs',
    );
    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'activityDescription': activityDescription,
              'diagnosticResult': ?diagnosticResult,
            }),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException(
        'Unable to reach the AutoCare server to save work log.',
      );
    }

    final body = _decodeJsonMap(response);
    if (response.statusCode != 201) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to save work log.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }

    return _parseWorkLog(
      body['workLog'] as Map<String, dynamic>,
      nowUtc: nowUtc,
    );
  }

  TechnicianChecklistItem _parseChecklistItem(Map<String, dynamic> json) {
    return TechnicianChecklistItem(
      itemId: (json['itemId'] as num).toInt(),
      serviceName: json['serviceName'] as String,
      quantity: json['quantity'].toString(),
      workStatus: json['workStatus'] as String,
      laborMinutes: (json['laborMinutes'] as num?)?.toInt(),
      workNotes: json['workNotes'] as String?,
    );
  }

  TechnicianWorkLog _parseWorkLog(
    Map<String, dynamic> json, {
    DateTime? nowUtc,
  }) {
    return TechnicianWorkLog(
      workLogId: (json['workLogId'] as num).toInt(),
      activityDescription: json['activityDescription'] as String,
      diagnosticResult: json['diagnosticResult'] as String?,
      technicianName: json['technicianName'] as String,
      createdAtLabel: formatPickupEstimate(
        json['createdAt'] as String?,
        nowUtc: nowUtc,
        serviceCenterOffset: serviceCenterOffset,
      ),
    );
  }

  /// Phase 3B (FR-10): Fetch active spare parts (omits unitPrice for technicians).
  Future<List<SparePartOption>> fetchParts({required String token}) async {
    final uri = Uri.parse('$_resolvedBaseUrl/api/v1/parts');
    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException('Unable to reach server for spare parts.');
    }
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to load spare parts.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    final list = body['parts'] as List<dynamic>;
    return list.map((raw) {
      final m = raw as Map<String, dynamic>;
      return SparePartOption(
        partId: (m['partId'] as num).toInt(),
        partNumber: m['partNumber'] as String,
        name: m['name'] as String,
        quantityInStock: (m['quantityInStock'] as num).toInt(),
        reorderLevel: (m['reorderLevel'] as num).toInt(),
        unitPrice: m['unitPrice'] as String?,
      );
    }).toList();
  }

  Future<SparePartOption> restockPart({
    required String token,
    required int partId,
    required int quantity,
    String? notes,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/advisor/parts/$partId/restock',
    );
    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'quantity': quantity, 'notes': ?notes}),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException('Unable to reach server to restock part.');
    }
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to restock part.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    final m = body['part'] as Map<String, dynamic>;
    return SparePartOption(
      partId: (m['partId'] as num).toInt(),
      partNumber: m['partNumber'] as String,
      name: m['name'] as String,
      quantityInStock: (m['quantityInStock'] as num).toInt(),
      reorderLevel: (m['reorderLevel'] as num).toInt(),
      unitPrice: m['unitPrice'] as String?,
    );
  }

  Future<({JobStatus orderStatus, List<OrderPartUsage> parts})>
  fetchOrderParts({required String token, required int serviceOrderId}) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/service-orders/$serviceOrderId/parts',
    );
    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException('Unable to reach server for order parts.');
    }
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to load order parts.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    final list = body['parts'] as List<dynamic>;
    return (
      orderStatus: parseStatus(body['orderStatus'] as String),
      parts: list
          .map((raw) => _parseOrderPartUsage(raw as Map<String, dynamic>))
          .toList(),
    );
  }

  Future<({JobStatus orderStatus, OrderPartUsage partUsage})>
  requestPartForOrder({
    required String token,
    required int serviceOrderId,
    required int partId,
    required int quantityRequested,
    String? notes,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/service-orders/$serviceOrderId/parts',
    );
    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'partId': partId,
              'quantityRequested': quantityRequested,
              'notes': ?notes,
            }),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException('Unable to reach server to request part.');
    }
    final body = _decodeJsonMap(response);
    if (response.statusCode != 201) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to request part.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    return (
      orderStatus: parseStatus(body['orderStatus'] as String),
      partUsage: _parseOrderPartUsage(
        body['partUsage'] as Map<String, dynamic>,
      ),
    );
  }

  Future<OrderPartUsage> markPartAvailable({
    required String token,
    required int serviceOrderId,
    required int partUsageId,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/service-orders/$serviceOrderId/parts/$partUsageId/mark-available',
    );
    final http.Response response;
    try {
      response = await _client
          .patch(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException(
        'Unable to reach server to mark part available.',
      );
    }
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to mark part available.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    return _parseOrderPartUsage(body['partUsage'] as Map<String, dynamic>);
  }

  Future<({JobStatus orderStatus, OrderPartUsage partUsage})>
  markPartUnavailableAndPause({
    required String token,
    required int serviceOrderId,
    required int partUsageId,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/service-orders/$serviceOrderId/parts/$partUsageId/mark-unavailable',
    );
    final http.Response response;
    try {
      response = await _client
          .patch(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException('Unable to reach server to pause order.');
    }
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to mark part unavailable.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    return (
      orderStatus: parseStatus(body['orderStatus'] as String),
      partUsage: _parseOrderPartUsage(
        body['partUsage'] as Map<String, dynamic>,
      ),
    );
  }

  Future<OrderPartUsage> cancelPartRequest({
    required String token,
    required int serviceOrderId,
    required int partUsageId,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/service-orders/$serviceOrderId/parts/$partUsageId/cancel',
    );
    final http.Response response;
    try {
      response = await _client
          .patch(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException(
        'Unable to reach server to cancel part request.',
      );
    }
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to cancel part request.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    return _parseOrderPartUsage(body['partUsage'] as Map<String, dynamic>);
  }

  Future<OrderPartUsage> issuePartRequest({
    required String token,
    required int serviceOrderId,
    required int partUsageId,
    required int quantityToUse,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/service-orders/$serviceOrderId/parts/$partUsageId/issue',
    );
    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'quantityToUse': quantityToUse}),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException('Unable to reach server to issue part.');
    }
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to issue part.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    return _parseOrderPartUsage(body['partUsage'] as Map<String, dynamic>);
  }

  Future<JobStatus> resumeServiceOrder({
    required String token,
    required int serviceOrderId,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/service-orders/$serviceOrderId/resume',
    );
    final http.Response response;
    try {
      response = await _client
          .post(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException('Unable to reach server to resume order.');
    }
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to resume service order.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    return parseStatus(body['status'] as String);
  }

  Future<JobStatus> completeServiceOrder({
    required String token,
    required int serviceOrderId,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/service-orders/$serviceOrderId/complete',
    );
    final http.Response response;
    try {
      response = await _client
          .post(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException('Unable to reach server to complete order.');
    }
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to complete service order.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    return parseStatus(body['status'] as String);
  }

  OrderPartUsage _parseOrderPartUsage(Map<String, dynamic> json) {
    return OrderPartUsage(
      partUsageId: (json['partUsageId'] as num).toInt(),
      serviceOrderId: (json['serviceOrderId'] as num).toInt(),
      partId: (json['partId'] as num).toInt(),
      partNumber: json['partNumber'] as String,
      partName: json['partName'] as String,
      quantityRequested: (json['quantityRequested'] as num).toInt(),
      quantityUsed: (json['quantityUsed'] as num).toInt(),
      status: json['status'] as String,
      currentStock: (json['currentStock'] as num).toInt(),
      notes: json['notes'] as String?,
      unitPriceCharged: json['unitPriceCharged'] as String?,
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // Phase 3C: Invoicing, Simulated Local Payment & Vehicle Handover (FR-13/14)
  // ───────────────────────────────────────────────────────────────────────────

  Future<ServiceInvoiceDetails> generateInvoice({
    required String token,
    required int serviceOrderId,
    String? notes,
    DateTime? nowUtc,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/service-orders/$serviceOrderId/invoice',
    );
    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              if (notes != null && notes.trim().isNotEmpty)
                'notes': notes.trim(),
            }),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException('Unable to reach server to generate invoice.');
    }
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to generate invoice.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    return _parseInvoice(
      body['invoice'] as Map<String, dynamic>,
      nowUtc: nowUtc,
    );
  }

  Future<ServiceInvoiceDetails?> fetchInvoice({
    required String token,
    required int serviceOrderId,
    bool allowNotFound = false,
    DateTime? nowUtc,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/service-orders/$serviceOrderId/invoice',
    );
    final http.Response response;
    try {
      response = await _client
          .get(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException('Unable to reach server to load invoice.');
    }
    final body = _decodeJsonMap(response);
    if (response.statusCode == 404 && allowNotFound) {
      return null;
    }
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to load invoice.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    return _parseInvoice(
      body['invoice'] as Map<String, dynamic>,
      nowUtc: nowUtc,
    );
  }

  Future<PaymentRecordResult> recordSimulatedPayment({
    required String token,
    required int serviceOrderId,
    required String idempotencyKey,
    required String amount,
    required String paymentMethod,
    String? notes,
    DateTime? nowUtc,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/service-orders/$serviceOrderId/invoice/payments',
    );
    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
              'Idempotency-Key': idempotencyKey,
            },
            body: jsonEncode({
              'amount': amount,
              'paymentMethod': paymentMethod,
              if (notes != null && notes.trim().isNotEmpty)
                'notes': notes.trim(),
            }),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException(
        'Network error while recording simulated payment. You can safely retry with the same attempt.',
      );
    }
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to record simulated payment.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    return PaymentRecordResult(
      replayed: body['replayed'] == true,
      paymentId: (body['paymentId'] as num).toInt(),
      invoice: _parseInvoice(
        body['invoice'] as Map<String, dynamic>,
        nowUtc: nowUtc,
      ),
    );
  }

  Future<DeliveryHandoverResult> deliverServiceOrder({
    required String token,
    required int serviceOrderId,
    required String receiverName,
    DateTime? nowUtc,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/service-orders/$serviceOrderId/deliver',
    );
    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'receiverName': receiverName.trim()}),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ApiException('Unable to reach server to complete handover.');
    }
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to complete vehicle handover.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    final invJson = body['invoice'] as Map<String, dynamic>?;
    return DeliveryHandoverResult(
      replayed: body['replayed'] == true,
      serviceOrderId: (body['serviceOrderId'] as num).toInt(),
      orderNumber: body['orderNumber'] as String,
      status: parseStatus(body['status'] as String),
      deliveredAtLabel: formatPickupEstimate(
        body['deliveredAt'] as String?,
        nowUtc: nowUtc,
        serviceCenterOffset: serviceCenterOffset,
      ),
      deliveredTo: body['deliveredTo'] as String?,
      invoice: invJson == null ? null : _parseInvoice(invJson, nowUtc: nowUtc),
    );
  }

  ServiceInvoiceDetails _parseInvoice(
    Map<String, dynamic> json, {
    DateTime? nowUtc,
  }) {
    final rawLines = (json['lines'] as List<dynamic>?) ?? const [];
    final rawPayments = (json['payments'] as List<dynamic>?) ?? const [];
    return ServiceInvoiceDetails(
      invoiceId: (json['invoiceId'] as num).toInt(),
      invoiceNumber: json['invoiceNumber'] as String,
      serviceOrderId: (json['serviceOrderId'] as num).toInt(),
      orderNumber: json['orderNumber'] as String,
      orderStatus: parseStatus(json['orderStatus'] as String),
      currency: (json['currency'] as String?) ?? 'EGP',
      issuedAtLabel: formatPickupEstimate(
        json['issuedAt'] as String?,
        nowUtc: nowUtc,
        serviceCenterOffset: serviceCenterOffset,
      ),
      servicesTotal: json['servicesTotal'] as String,
      partsTotal: json['partsTotal'] as String,
      discount: json['discount'] as String,
      totalAmount: json['totalAmount'] as String,
      amountPaid: json['amountPaid'] as String,
      remainingBalance: json['remainingBalance'] as String,
      paymentStatus: json['paymentStatus'] as String,
      paidAtLabel: formatPickupEstimate(
        json['paidAt'] as String?,
        nowUtc: nowUtc,
        serviceCenterOffset: serviceCenterOffset,
      ),
      noPaymentDue: json['noPaymentDue'] == true,
      deliveredAtLabel: formatPickupEstimate(
        json['deliveredAt'] as String?,
        nowUtc: nowUtc,
        serviceCenterOffset: serviceCenterOffset,
      ),
      deliveredTo: json['deliveredTo'] as String?,
      notes: json['notes'] as String?,
      lines: rawLines.map((raw) {
        final m = raw as Map<String, dynamic>;
        return InvoiceLineItem(
          lineType: m['lineType'] as String,
          description: m['description'] as String,
          partNumber: m['partNumber'] as String?,
          quantity: m['quantity'].toString(),
          unitPrice: m['unitPrice'] as String,
          lineTotal: m['lineTotal'] as String,
        );
      }).toList(),
      payments: rawPayments.map((raw) {
        final m = raw as Map<String, dynamic>;
        return InvoicePaymentRecord(
          paymentId: (m['paymentId'] as num).toInt(),
          amount: m['amount'] as String,
          paymentMethod: m['paymentMethod'] as String,
          paymentStatus: m['paymentStatus'] as String,
          paymentDateLabel: formatPickupEstimate(
            m['paymentDate'] as String?,
            nowUtc: nowUtc,
            serviceCenterOffset: serviceCenterOffset,
          ),
          transactionReference: m['transactionReference'] as String?,
          notes: m['notes'] as String?,
        );
      }).toList(),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // Checkpoint 1: Customers, Vehicles, Appointments & History (FR-01..04, 15)
  // ───────────────────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> fetchCustomerVehicles({
    required String token,
  }) async {
    final uri = Uri.parse('$_resolvedBaseUrl/api/v1/customer/vehicles');
    final response = await _client
        .get(uri, headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 10));
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to load vehicles.',
        statusCode: response.statusCode,
      );
    }
    return (body['vehicles'] as List<dynamic>).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> fetchVehicleHistory({
    required String token,
    required int vehicleId,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/vehicles/$vehicleId/history',
    );
    final response = await _client
        .get(uri, headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 10));
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to load vehicle history.',
        statusCode: response.statusCode,
      );
    }
    return body;
  }

  Future<List<Map<String, dynamic>>> fetchActiveServiceTypes({
    required String token,
  }) async {
    final uri = Uri.parse('$_resolvedBaseUrl/api/v1/service-types');
    final response = await _client
        .get(uri, headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 10));
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to load service types.',
        statusCode: response.statusCode,
      );
    }
    return (body['serviceTypes'] as List<dynamic>).cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> fetchAppointments({
    required String token,
  }) async {
    final uri = Uri.parse('$_resolvedBaseUrl/api/v1/appointments');
    final response = await _client
        .get(uri, headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 10));
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to load appointments.',
        statusCode: response.statusCode,
      );
    }
    return (body['appointments'] as List<dynamic>).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> bookAppointment({
    required String token,
    required int vehicleId,
    required String requestedDatetimeIso,
    required String problemDescription,
    required List<int> serviceTypeIds,
  }) async {
    final uri = Uri.parse('$_resolvedBaseUrl/api/v1/appointments');
    final response = await _client
        .post(
          uri,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'vehicleId': vehicleId,
            'requestedDatetime': requestedDatetimeIso,
            'problemDescription': problemDescription,
            'serviceTypeIds': serviceTypeIds,
          }),
        )
        .timeout(const Duration(seconds: 10));
    final body = _decodeJsonMap(response);
    if (response.statusCode != 201) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to book appointment.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    return body['appointment'] as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> convertAppointmentToOrder({
    required String token,
    required int appointmentId,
    required int odometerInKm,
    String? estimatedCompletionIso,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/appointments/$appointmentId/checkin',
    );
    final response = await _client
        .post(
          uri,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'odometerInKm': odometerInKm,
            'estimatedCompletion': ?estimatedCompletionIso,
          }),
        )
        .timeout(const Duration(seconds: 10));
    final body = _decodeJsonMap(response);
    if (response.statusCode != 201) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to convert appointment.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    return body;
  }

  Future<List<Map<String, dynamic>>> searchCustomers({
    required String token,
    String query = '',
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/advisor/customers?q=${Uri.encodeQueryComponent(query)}',
    );
    final response = await _client
        .get(uri, headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 10));
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to search customers.',
        statusCode: response.statusCode,
      );
    }
    return (body['customers'] as List<dynamic>).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> createCustomer({
    required String token,
    required String fullName,
    required String phone,
    String? email,
    String? address,
  }) async {
    final uri = Uri.parse('$_resolvedBaseUrl/api/v1/advisor/customers');
    final response = await _client
        .post(
          uri,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'fullName': fullName,
            'phone': phone,
            if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
            if (address != null && address.trim().isNotEmpty)
              'address': address.trim(),
          }),
        )
        .timeout(const Duration(seconds: 10));
    final body = _decodeJsonMap(response);
    if (response.statusCode != 201) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to create customer.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    return body['customer'] as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> _accountRequest(
    String path, {
    String? token,
    Map<String, dynamic>? fields,
    bool patch = false,
  }) async {
    final uri = Uri.parse('$_resolvedBaseUrl/api/v1/$path');
    final headers = {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
    final request = patch ? _client.patch : _client.post;
    final response = await request(
      uri,
      headers: headers,
      body: jsonEncode(fields ?? {}),
    ).timeout(const Duration(seconds: 10));
    final data = _decodeJsonMap(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        data['error'] as String? ?? 'Request failed',
        statusCode: response.statusCode,
      );
    }
    return data;
  }

  Future<Map<String, dynamic>> editCustomer(
    String token,
    int id,
    Map<String, String> fields,
  ) => _accountRequest(
    'advisor/customers/$id',
    token: token,
    fields: fields,
    patch: true,
  );
  Future<Map<String, dynamic>> deactivateCustomer(String token, int id) =>
      _accountRequest('advisor/customers/$id/deactivate', token: token);
  Future<Map<String, dynamic>> issueRecovery(String token, int id) =>
      _accountRequest('advisor/customers/$id/recovery', token: token);
  Future<Map<String, dynamic>> recoverOwner(
    String code,
    String username,
    String password,
  ) => _accountRequest(
    'auth/recover',
    fields: {'code': code, 'username': username, 'password': password},
  );
  Future<Map<String, dynamic>> requestDeletion(String token) =>
      _accountRequest('customer/deletion-request', token: token);

  Future<Map<String, dynamic>> issueCustomerActivationToken({
    required String token,
    required int customerId,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/advisor/customers/$customerId/activation-token',
    );
    final response = await _client
        .post(uri, headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 10));
    final body = _decodeJsonMap(response);
    if (response.statusCode != 201) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to issue activation token.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    return body;
  }

  Future<Map<String, dynamic>> activateCustomerAccount({
    required String activationToken,
    required String username,
    required String password,
  }) async {
    final uri = Uri.parse('$_resolvedBaseUrl/api/v1/auth/activate-customer');
    final response = await _client
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'token': activationToken,
            'username': username,
            'password': password,
          }),
        )
        .timeout(const Duration(seconds: 10));
    final body = _decodeJsonMap(response);
    if (response.statusCode != 201) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to activate account.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    return body;
  }

  Future<Map<String, dynamic>> registerVehicle({
    required String token,
    required int customerId,
    required String plateNumber,
    required String make,
    required String model,
    required int modelYear,
    String? vin,
    int currentOdometerKm = 0,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/advisor/customers/$customerId/vehicles',
    );
    final response = await _client
        .post(
          uri,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'plateNumber': plateNumber,
            'make': make,
            'model': model,
            'modelYear': modelYear,
            if (vin != null && vin.trim().isNotEmpty) 'vin': vin.trim(),
            'currentOdometerKm': currentOdometerKm,
          }),
        )
        .timeout(const Duration(seconds: 10));
    final body = _decodeJsonMap(response);
    if (response.statusCode != 201) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to register vehicle.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    return body['vehicle'] as Map<String, dynamic>;
  }

  // ───────────────────────────────────────────────────────────────────────────
  // Checkpoint 2: Cancellations, Admin Overview, Reminders & Notifications
  // ───────────────────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> fetchAdminRecords({
    required String token,
    required AdminSection section,
  }) async {
    final result = await _adminRequest(token, section);
    return (result[section.listField] as List).cast<Map<String, dynamic>>();
  }

  Future<void> saveAdminRecord({
    required String token,
    required AdminSection section,
    int? id,
    required Map<String, dynamic> fields,
  }) async {
    final allowed = section.fields(id == null);
    final payload = {
      for (final entry in fields.entries)
        if (allowed.contains(entry.key)) entry.key: entry.value,
    };
    await _adminRequest(token, section, id: id, fields: payload);
  }

  Future<Map<String, dynamic>> _adminRequest(
    String token,
    AdminSection section, {
    int? id,
    Map<String, dynamic>? fields,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/admin/${section.path}${id == null ? "" : "/$id"}',
    );
    final headers = {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
    final response =
        await (fields == null
                ? _client.get(uri, headers: headers)
                : id == null
                ? _client.post(uri, headers: headers, body: jsonEncode(fields))
                : _client.patch(
                    uri,
                    headers: headers,
                    body: jsonEncode(fields),
                  ))
            .timeout(const Duration(seconds: 10));
    final data = _decodeJsonMap(response);
    if (response.statusCode != (fields != null && id == null ? 201 : 200)) {
      throw ApiException(
        (data['error'] as String?) ?? 'Unable to process this request.',
        statusCode: response.statusCode,
      );
    }
    return data;
  }

  Future<Map<String, dynamic>> fetchAdminOverview({
    required String token,
  }) async {
    final uri = Uri.parse('$_resolvedBaseUrl/api/v1/admin/overview');
    final response = await _client
        .get(uri, headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 10));
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to load admin overview.',
        statusCode: response.statusCode,
      );
    }
    return body;
  }

  Future<Map<String, dynamic>> evaluateMaintenanceReminders({
    required String token,
  }) async {
    final uri = Uri.parse('$_resolvedBaseUrl/api/v1/admin/reminders/evaluate');
    final response = await _client
        .post(
          uri,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({}),
        )
        .timeout(const Duration(seconds: 10));
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to evaluate reminders.',
        statusCode: response.statusCode,
      );
    }
    return body;
  }

  Future<List<Map<String, dynamic>>> fetchCustomerNotifications({
    required String token,
  }) async {
    final uri = Uri.parse('$_resolvedBaseUrl/api/v1/customer/notifications');
    final response = await _client
        .get(uri, headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 10));
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to load notifications.',
        statusCode: response.statusCode,
      );
    }
    return (body['notifications'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
  }

  Future<void> markNotificationRead({
    required String token,
    required int notificationId,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/customer/notifications/$notificationId/read',
    );
    final response = await _client
        .patch(uri, headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 10));
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to mark notification read.',
        statusCode: response.statusCode,
      );
    }
  }

  Future<Map<String, dynamic>> cancelServiceOrder({
    required String token,
    required int serviceOrderId,
    required String reason,
    bool customerApprovedCancellation = false,
    bool customerRefusedDelay = false,
  }) async {
    final uri = Uri.parse(
      '$_resolvedBaseUrl/api/v1/service-orders/$serviceOrderId/cancel',
    );
    final response = await _client
        .post(
          uri,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'reason': reason,
            'customerApprovedCancellation': customerApprovedCancellation,
            'customerRefusedDelay': customerRefusedDelay,
          }),
        )
        .timeout(const Duration(seconds: 10));
    final body = _decodeJsonMap(response);
    if (response.statusCode != 200) {
      throw ApiException(
        (body['error'] as String?) ?? 'Failed to cancel service order.',
        statusCode: response.statusCode,
        code: body['code'] as String?,
      );
    }
    return body;
  }

  Map<String, dynamic> _decodeJsonMap(http.Response response) {
    try {
      return jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException(
        'Unexpected server response (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
  }
}

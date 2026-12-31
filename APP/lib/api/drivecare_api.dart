import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'models.dart';

class ApiException implements Exception {
  const ApiException(
    this.message, {
    this.statusCode,
    this.code,
    this.offline = false,
  });

  final String message;
  final int? statusCode;
  final String? code;

  /// No HTTP answer at all: the server is stopped or unreachable.
  final bool offline;

  @override
  String toString() => message;
}

/// One client for the AutoCare Express API: sign-in, customer data, the
/// Ask AutoCare chat, and the technician model demo.
class DriveCareApi {
  DriveCareApi({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      baseUrl = baseUrl ?? ApiConfig.baseUrl;

  final http.Client _client;
  final String baseUrl;

  AuthSession? _session;
  AuthSession? get session => _session;
  String? get token => _session?.token;
  bool get hasSession => _session != null;

  void clearSession() => _session = null;

  // ── Core request helper ───────────────────────────────────────────────────

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Duration timeout = const Duration(seconds: 10),
    bool auth = true,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final headers = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      if (auth && token != null) 'Authorization': 'Bearer $token',
    };

    final http.Response response;
    try {
      final pending = switch (method) {
        'POST' => _client.post(uri, headers: headers, body: jsonEncode(body ?? {})),
        'PUT' => _client.put(uri, headers: headers, body: jsonEncode(body ?? {})),
        'PATCH' => _client.patch(uri, headers: headers, body: jsonEncode(body ?? {})),
        _ => _client.get(uri, headers: headers),
      };
      response = await pending.timeout(timeout);
    } catch (_) {
      throw const ApiException(
        'Cannot reach the AutoCare server. Check your connection and try again.',
        offline: true,
      );
    }

    Map<String, dynamic> data;
    try {
      data = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException(
        'Unexpected server response (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _messageFor(response.statusCode, data),
        statusCode: response.statusCode,
        code: data['code'] as String?,
      );
    }
    return data;
  }

  String _messageFor(int status, Map<String, dynamic> data) {
    final serverError = data['error'];
    if (serverError is String && serverError.trim().isNotEmpty) {
      return serverError;
    }
    return switch (status) {
      400 => 'The request was not valid.',
      401 => 'Wrong name or password.',
      403 => 'This account has no access.',
      404 => 'Not found.',
      409 => 'That action is not allowed now.',
      429 => 'Too many requests. Try again in a minute.',
      503 => 'The AutoCare service is not available now. Try again later.',
      _ => 'Request failed ($status).',
    };
  }

  // ── Health ────────────────────────────────────────────────────────────────

  Future<bool> health() async {
    try {
      final data = await _send('GET', '/api/v1/health', auth: false);
      return data['status'] == 'ok';
    } catch (_) {
      return false;
    }
  }

  // ── Authentication ────────────────────────────────────────────────────────

  Future<AuthSession> login({
    required String username,
    required String password,
  }) async {
    final data = await _send(
      'POST',
      '/api/v1/auth/login',
      auth: false,
      timeout: const Duration(seconds: 6),
      body: {'username': username.trim(), 'password': password},
    );
    final user = (data['user'] as Map).cast<String, dynamic>();
    final session = AuthSession(
      token: data['token'] as String,
      userId: (user['userId'] as num).toInt(),
      username: (user['username'] as String?) ?? username.trim(),
      role: UserRole.parse(user['role'] as String?),
      fullName:
          (user['fullName'] as String?) ??
          (user['username'] as String?) ??
          username.trim(),
    );
    _session = session;
    return session;
  }

  /// Owner account activation with the single-use code from the service center.
  Future<void> activateAccount({
    required String code,
    required String username,
    required String password,
  }) async {
    await _send(
      'POST',
      '/api/v1/auth/activate-customer',
      auth: false,
      body: {
        'token': code.trim(),
        'username': username.trim(),
        'password': password,
      },
    );
  }

  // ── Customer home, vehicles and history ───────────────────────────────────

  Future<HomeSnapshot> customerHome() async {
    final data = await _send('GET', '/api/v1/customer/home');

    final vehicleJson = data['vehicle'];
    final vehicle = vehicleJson is Map
        ? Vehicle.fromJson(vehicleJson.cast<String, dynamic>())
        : null;

    final orderJson = data['activeOrder'];
    ActiveOrder? order;
    if (orderJson is Map) {
      final map = orderJson.cast<String, dynamic>();
      order = ActiveOrder(
        serviceOrderId: map['serviceOrderId'] is num
            ? (map['serviceOrderId'] as num).toInt()
            : null,
        orderNumber: '${map['orderNumber'] ?? ''}',
        status: JobStatus.parse(map['status'] as String?),
        statusSummary: '${map['statusSummary'] ?? ''}',
        estimatedCompletionLabel: _formatWhen(map['estimatedCompletion']),
        waitingReasonLabel: map['waitingReasonLabel'] as String?,
        cancellationReason: map['cancellationReason'] as String?,
      );
    }

    final apptJson = data['upcomingAppointment'];
    Appointment? appointment;
    if (apptJson is Map) {
      final map = apptJson.cast<String, dynamic>();
      final services = <String>[];
      final raw = map['requestedServices'];
      if (raw is List) {
        services.addAll(raw.map((item) => '$item'));
      }
      appointment = Appointment(
        appointmentId: map['appointmentId'] is num
            ? (map['appointmentId'] as num).toInt()
            : 0,
        appointmentNumber: '${map['appointmentNumber'] ?? ''}',
        status: 'BOOKED',
        requestedDateTimeIso: '${map['requestedDateTime'] ?? ''}',
        requestedServices: services,
        problemDescription: map['problemDescription'] as String?,
      );
    }

    return HomeSnapshot(
      vehicle: vehicle,
      activeOrder: order,
      upcomingAppointment: appointment,
    );
  }

  Future<List<Vehicle>> customerVehicles() async {
    final data = await _send('GET', '/api/v1/customer/vehicles');
    final raw = data['vehicles'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => Vehicle.fromJson(item.cast<String, dynamic>()))
        .toList();
  }

  Future<List<HistoryVisit>> vehicleHistory(int vehicleId) async {
    final data = await _send('GET', '/api/v1/vehicles/$vehicleId/history');
    for (final key in ['history', 'visits', 'orders', 'serviceOrders']) {
      final raw = data[key];
      if (raw is List) {
        return raw
            .whereType<Map>()
            .map((item) => HistoryVisit.fromJson(item.cast<String, dynamic>()))
            .toList();
      }
    }
    return const [];
  }

  // ── Appointments ──────────────────────────────────────────────────────────

  Future<({String currency, List<ServiceType> types})> serviceTypes() async {
    final data = await _send('GET', '/api/v1/service-types');
    final raw = data['serviceTypes'];
    final types = raw is List
        ? raw
              .whereType<Map>()
              .map((item) => ServiceType.fromJson(item.cast<String, dynamic>()))
              .toList()
        : <ServiceType>[];
    return (currency: (data['currency'] as String?) ?? 'EGP', types: types);
  }

  Future<List<Appointment>> appointments() async {
    final data = await _send('GET', '/api/v1/appointments');
    final raw = data['appointments'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => Appointment.fromJson(item.cast<String, dynamic>()))
        .toList();
  }

  Future<Appointment> bookAppointment({
    required int vehicleId,
    required DateTime whenUtc,
    required String problemDescription,
    required List<int> serviceTypeIds,
  }) async {
    final data = await _send(
      'POST',
      '/api/v1/appointments',
      body: {
        'vehicleId': vehicleId,
        'requestedDatetime': whenUtc.toUtc().toIso8601String(),
        'problemDescription': problemDescription,
        'serviceTypeIds': serviceTypeIds,
      },
    );
    final raw = data['appointment'];
    return Appointment.fromJson(
      raw is Map ? raw.cast<String, dynamic>() : const {},
    );
  }

  // ── Notifications ─────────────────────────────────────────────────────────

  Future<List<AppNotification>> notifications() async {
    final data = await _send('GET', '/api/v1/customer/notifications');
    final raw = data['notifications'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => AppNotification.fromJson(item.cast<String, dynamic>()))
        .toList();
  }

  Future<void> markNotificationRead(int notificationId) async {
    await _send('PATCH', '/api/v1/customer/notifications/$notificationId/read');
  }

  // ── Ask AutoCare (symptom chat) ───────────────────────────────────────────

  Future<ChatReply> askAutoCare({
    required String language,
    required String message,
    int? vehicleId,
    List<Map<String, String>> history = const [],
  }) async {
    final data = await _send(
      'POST',
      '/api/v1/ai/symptom-chat',
      timeout: const Duration(seconds: 16),
      body: {
        'language': language,
        'message': message,
        'vehicleId': ?vehicleId,
        'history': history,
      },
    );
    return ChatReply.fromJson(data);
  }

  // ── Technician model demo (engine + OBD forests) ──────────────────────────

  /// Runs the trained OBD model on a fictional scan fixture. Only a technician
  /// account can call this; the server also answers 403 for other roles.
  Future<DiagnosticPrediction?> runObdModelDemo() async {
    if (_session?.role != UserRole.technician) return null;

    String formPath;
    String predictPath;
    if (ApiConfig.hostedDiagnosticsDemo) {
      formPath = '/api/v1/technician/diagnostics-demo/obd';
      predictPath = formPath;
    } else {
      final orders = await technicianOrders();
      final active = orders.firstWhere(
        (order) => JobStatus.parse(order['status'] as String?) == JobStatus.inService,
        orElse: () => const {},
      );
      final orderId = active['serviceOrderId'];
      if (orderId == null) return null;
      formPath =
          '/api/v1/technician/orders/$orderId/obd-diagnostics/demo';
      predictPath = formPath;
    }

    final form = await _send('GET', formPath);
    final fixtures = form['fixtures'];
    if (fixtures is! List || fixtures.isEmpty) return null;
    final first = (fixtures.first as Map).cast<String, dynamic>();
    final readings = (first['readings'] as Map).cast<String, dynamic>();

    final result = await _send('POST', predictPath, body: {'readings': readings});
    final codes = result['codes'];
    final scores = result['scores'];
    final labels = codes is List ? codes.map((code) => '$code').toList() : <String>[];
    final values = scores is List
        ? scores.map((score) => (score as num).toDouble()).toList()
        : <double>[];

    return DiagnosticPrediction(
      labels: labels,
      scores: values,
      readings: readings.map((key, value) => MapEntry(key, (value as num).toDouble())),
      fictionalOnly: result['fictionalOnly'] == true,
      bestLabel: labels.isEmpty ? null : labels[_bestIndex(values)],
    );
  }

  /// Reads the field list of the engine model demo (units and safe ranges).
  Future<List<DiagnosticField>> diagnosticFields({bool obd = false}) async {
    if (_session?.role != UserRole.technician) return const [];
    final path = ApiConfig.hostedDiagnosticsDemo
        ? '/api/v1/technician/diagnostics-demo/${obd ? 'obd' : 'engine'}'
        : '/api/v1/technician/orders/0/${obd ? 'obd' : 'engine'}-diagnostics/demo';
    final data = await _send('GET', path);
    final fields = data['fields'];
    if (fields is! List) return const [];
    return fields.whereType<Map>().map((field) {
      final map = field.cast<String, dynamic>();
      return DiagnosticField(
        name: '${map['name'] ?? ''}',
        unit: '${map['unit'] ?? ''}',
        min: (map['min'] as num?)?.toDouble(),
        max: (map['max'] as num?)?.toDouble(),
      );
    }).toList();
  }

  // ── Staff operations used by the same database ────────────────────────────

  Future<List<Map<String, dynamic>>> technicianOrders() async {
    final data = await _send('GET', '/api/v1/technician/orders');
    final raw = data['orders'];
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((item) => item.cast<String, dynamic>()).toList();
  }

  /// Customer-safe order details. Workshop-only fields in the payload are not
  /// mapped, so they cannot reach the UI.
  Future<CustomerOrderDetails> fetchOrderDetails(int serviceOrderId) async {
    final data = await _send(
      'GET',
      '/api/v1/service-orders/$serviceOrderId/details',
    );
    final details = CustomerOrderDetails.fromJson(data);
    return CustomerOrderDetails(
      serviceOrderId: details.serviceOrderId,
      orderNumber: details.orderNumber,
      status: details.status,
      statusSummary: details.statusSummary,
      plateNumber: details.plateNumber,
      vehicleName: details.vehicleName,
      currentOdometerKm: details.currentOdometerKm,
      reportedProblem: details.reportedProblem,
      estimatedCompletionLabel: _formatWhen(details.estimatedCompletionLabel),
      waitingReasonLabel: details.waitingReasonLabel,
      cancellationReason: details.cancellationReason,
      estimate: details.estimate,
    );
  }

  Future<Map<String, dynamic>> orderWork(int serviceOrderId) =>
      _send('GET', '/api/v1/technician/orders/$serviceOrderId/work');

  Future<List<Map<String, dynamic>>> advisorOrders() async {
    final data = await _send('GET', '/api/v1/advisor/orders');
    final raw = data['orders'];
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((item) => item.cast<String, dynamic>()).toList();
  }

  Future<Map<String, dynamic>> decideEstimate({
    required int serviceOrderId,
    required int versionNumber,
    required String versionHash,
    required String decision,
    String? note,
  }) => _send(
    'POST',
    '/api/v1/service-orders/$serviceOrderId/estimate/decision',
    body: {
      'versionNumber': versionNumber,
      'versionHash': versionHash,
      'decision': decision,
      if (note != null && note.trim().isNotEmpty) 'decisionNote': note.trim(),
    },
  );

  Future<Map<String, dynamic>> cancelOrder({
    required int serviceOrderId,
    required String reason,
  }) => _send(
    'POST',
    '/api/v1/service-orders/$serviceOrderId/cancel',
    body: {'reason': reason, 'customerApprovedCancellation': true},
  );

  // ── Technician workspace ──────────────────────────────────────────────────

  Future<List<TechOrder>> fetchTechnicianOrders() async {
    final data = await _send('GET', '/api/v1/technician/orders');
    final raw = data['orders'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => TechOrder.fromJson(item.cast<String, dynamic>()))
        .toList();
  }

  Future<TechnicianOrderWork> fetchTechnicianWork(int serviceOrderId) async {
    final data = await _send(
      'GET',
      '/api/v1/technician/orders/$serviceOrderId/work',
    );
    return TechnicianOrderWork.fromJson(data);
  }

  Future<Map<String, dynamic>> startTechnicianOrder(int serviceOrderId) =>
      _send(
        'PATCH',
        '/api/v1/technician/orders/$serviceOrderId/status',
        body: {'newStatus': 'IN_SERVICE'},
      );

  Future<Map<String, dynamic>> updateWorkItem({
    required int serviceOrderId,
    required int itemId,
    String? workStatus,
    int? laborMinutes,
    String? workNotes,
  }) => _send(
    'PATCH',
    '/api/v1/technician/orders/$serviceOrderId/items/$itemId',
    body: {
      'workStatus': ?workStatus,
      'laborMinutes': ?laborMinutes,
      'workNotes': ?workNotes,
    },
  );

  Future<Map<String, dynamic>> addWorkLog({
    required int serviceOrderId,
    required String activityDescription,
    String? diagnosticResult,
  }) => _send(
    'POST',
    '/api/v1/technician/orders/$serviceOrderId/work-logs',
    body: {
      'activityDescription': activityDescription,
      if (diagnosticResult != null && diagnosticResult.trim().isNotEmpty)
        'diagnosticResult': diagnosticResult.trim(),
    },
  );

  Future<Map<String, dynamic>> completeServiceOrder(int serviceOrderId) =>
      _send('POST', '/api/v1/service-orders/$serviceOrderId/complete');

  Future<Map<String, dynamic>> resumeServiceOrder(int serviceOrderId) =>
      _send('POST', '/api/v1/service-orders/$serviceOrderId/resume');

  /// Reads the hosted model demo form (fields, units, safe ranges).
  Future<Map<String, dynamic>> diagnosticsForm(String kind) =>
      _send('GET', '/api/v1/technician/diagnostics-demo/$kind');

  /// Posts sensor readings to the hosted model demo. The server answers 503
  /// when the demo is not enabled; nothing is written to the database.
  Future<DiagnosticPrediction> runDiagnostics({
    required String kind,
    required Map<String, double> readings,
  }) async {
    final data = await _send(
      'POST',
      '/api/v1/technician/diagnostics-demo/$kind',
      body: {'readings': readings},
    );
    final rawCodes = data['codes'];
    final rawScores = data['scores'];
    final labels = rawCodes is List
        ? rawCodes.map((code) => '$code').toList()
        : <String>[];
    final scores = rawScores is List
        ? rawScores.map((score) => (score as num).toDouble()).toList()
        : <double>[];
    if (scores.isEmpty || scores.length != (labels.isEmpty ? 4 : labels.length)) {
      throw const ApiException(
        'The diagnostics model returned an invalid result.',
        statusCode: 503,
      );
    }
    return DiagnosticPrediction(
      labels: labels.isEmpty
          ? const ['Class 0', 'Class 1', 'Class 2', 'Class 3']
          : labels,
      scores: scores,
      readings: readings,
      fictionalOnly: data['fictionalOnly'] == true,
      classId: data['classId'] is num
          ? (data['classId'] as num).toInt()
          : null,
      bestLabel: labels.isEmpty ? null : labels[_bestIndex(scores)],
    );
  }

  // ── Service advisor workspace ─────────────────────────────────────────────

  Future<List<AdvisorOrder>> fetchAdvisorOrders() async {
    final data = await _send('GET', '/api/v1/advisor/orders');
    final raw = data['orders'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => AdvisorOrder.fromJson(item.cast<String, dynamic>()))
        .toList();
  }

  Future<List<TechnicianSummary>> advisorTechnicians() async {
    final data = await _send('GET', '/api/v1/advisor/technicians');
    final raw = data['technicians'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => TechnicianSummary.fromJson(item.cast<String, dynamic>()))
        .toList();
  }

  Future<Map<String, dynamic>> assignTechnician({
    required int serviceOrderId,
    required int technicianId,
    String? notes,
  }) => _send(
    'PUT',
    '/api/v1/service-orders/$serviceOrderId/assignment',
    body: {
      'technicianId': technicianId,
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
    },
  );

  Future<Map<String, dynamic>> updateEstimatedCompletion({
    required int serviceOrderId,
    required String? isoUtc,
  }) => _send(
    'PATCH',
    '/api/v1/service-orders/$serviceOrderId/estimated-completion',
    body: {'estimatedCompletion': isoUtc},
  );

  Future<List<StaffCustomer>> searchCustomers({String query = ''}) async {
    final suffix = query.trim().isEmpty
        ? ''
        : '?q=${Uri.encodeQueryComponent(query.trim())}';
    final data = await _send('GET', '/api/v1/advisor/customers$suffix');
    final raw = data['customers'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => StaffCustomer.fromJson(item.cast<String, dynamic>()))
        .toList();
  }

  Future<Map<String, dynamic>> updateCustomer({
    required int customerId,
    String? fullName,
    String? phone,
    String? email,
    String? address,
  }) => _send(
    'PATCH',
    '/api/v1/advisor/customers/$customerId',
    body: {
      'fullName': ?fullName,
      'phone': ?phone,
      'email': ?email,
      'address': ?address,
    },
  );

  Future<Map<String, dynamic>> deactivateCustomer(int customerId) => _send(
    'POST',
    '/api/v1/advisor/customers/$customerId/deactivate',
  );

  /// Creates a customer record. It has no login until the customer activates
  /// an account with the one-time code from the service center.
  Future<int> createCustomer({
    required String fullName,
    required String phone,
    String? email,
    String? address,
  }) async {
    final data = await _send(
      'POST',
      '/api/v1/advisor/customers',
      body: {
        'fullName': fullName.trim(),
        'phone': phone.trim(),
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
        if (address != null && address.trim().isNotEmpty)
          'address': address.trim(),
      },
    );
    final customer = (data['customer'] as Map?)?.cast<String, dynamic>();
    final id = customer?['customerId'];
    if (id is num) return id.toInt();
    throw const ApiException(
      'The server did not return the new customer.',
      statusCode: 500,
    );
  }

  /// Registers a car under an existing customer.
  Future<void> registerVehicle({
    required int customerId,
    required String plateNumber,
    required String make,
    required String model,
    required int modelYear,
    required int currentOdometerKm,
    String? vin,
  }) async {
    await _send(
      'POST',
      '/api/v1/advisor/customers/$customerId/vehicles',
      body: {
        'plateNumber': plateNumber.trim(),
        'make': make.trim(),
        'model': model.trim(),
        'modelYear': modelYear,
        'currentOdometerKm': currentOdometerKm,
        if (vin != null && vin.trim().isNotEmpty) 'vin': vin.trim(),
      },
    );
  }


  // ── Spare parts ───────────────────────────────────────────────────────────

  /// Active parts. The advisor also gets the unit price.
  Future<List<SparePart>> partsCatalog() async {
    final data = await _send('GET', '/api/v1/parts');
    return _partsFrom(data);
  }

  /// Every part, including inactive ones. Admin only.
  Future<List<SparePart>> adminParts() async {
    final data = await _send('GET', '/api/v1/admin/parts');
    return _partsFrom(data);
  }

  /// Adds a new part to the store. Admin only.
  Future<SparePart> createPart({
    required String partNumber,
    required String name,
    required String unitPrice,
    required int reorderLevel,
    required int quantityInStock,
  }) async {
    final data = await _send(
      'POST',
      '/api/v1/admin/parts',
      body: {
        'partNumber': partNumber.trim(),
        'name': name.trim(),
        'unitPrice': unitPrice.trim(),
        'reorderLevel': reorderLevel,
        'quantityInStock': quantityInStock,
      },
    );
    final part = (data['part'] as Map?)?.cast<String, dynamic>();
    if (part == null) {
      throw const ApiException(
        'The server did not return the new part.',
        statusCode: 500,
      );
    }
    return SparePart.fromJson(part);
  }

  /// Adds stock to an existing part. Advisor only.
  Future<SparePart> restockPart({
    required int partId,
    required int quantity,
    String? notes,
  }) async {
    final data = await _send(
      'POST',
      '/api/v1/advisor/parts/$partId/restock',
      body: {
        'quantity': quantity,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
    final part = (data['part'] as Map?)?.cast<String, dynamic>();
    if (part == null) {
      throw const ApiException(
        'The server did not return the part.',
        statusCode: 500,
      );
    }
    return SparePart.fromJson(part);
  }

  /// Parts asked for on one service order.
  Future<List<OrderPart>> orderParts(int serviceOrderId) async {
    final data = await _send(
      'GET',
      '/api/v1/service-orders/$serviceOrderId/parts',
    );
    final raw = data['parts'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => OrderPart.fromJson(item.cast<String, dynamic>()))
        .toList();
  }

  /// Asks the store for a part on an IN_SERVICE order.
  Future<void> requestPart({
    required int serviceOrderId,
    required int partId,
    required int quantity,
    String? notes,
  }) async {
    await _send(
      'POST',
      '/api/v1/service-orders/$serviceOrderId/parts',
      body: {
        'partId': partId,
        'quantityRequested': quantity,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
  }

  List<SparePart> _partsFrom(Map<String, dynamic> data) {
    final raw = data['parts'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => SparePart.fromJson(item.cast<String, dynamic>()))
        .toList();
  }

  // ── Admin workspace ──────────────────────────────────────────────────────

  Future<AdminOverview> fetchAdminOverview() async {
    final data = await _send('GET', '/api/v1/admin/overview');
    return AdminOverview.fromJson(data);
  }

  Future<List<Employee>> fetchEmployees() async {
    final data = await _send('GET', '/api/v1/admin/employees');
    final raw = data['employees'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => Employee.fromJson(item.cast<String, dynamic>()))
        .toList();
  }

  Future<Employee> createEmployee({
    required String username,
    required String password,
    required String fullName,
    required String email,
    required String role,
    String? phone,
    String? specialty,
  }) async {
    final data = await _send(
      'POST',
      '/api/v1/admin/employees',
      body: {
        'username': username,
        'password': password,
        'fullName': fullName,
        'email': email,
        'role': role,
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        if (specialty != null && specialty.trim().isNotEmpty)
          'specialty': specialty.trim(),
      },
    );
    final raw = data['employee'];
    return Employee.fromJson(
      raw is Map ? raw.cast<String, dynamic>() : const {},
    );
  }

  Future<Employee> updateEmployee({
    required int employeeId,
    String? fullName,
    String? role,
    bool? isActive,
  }) async {
    final data = await _send(
      'PATCH',
      '/api/v1/admin/employees/$employeeId',
      body: {
        'fullName': ?fullName,
        'role': ?role,
        'isActive': ?isActive,
      },
    );
    final raw = data['employee'];
    return Employee.fromJson(
      raw is Map ? raw.cast<String, dynamic>() : const {},
    );
  }

  Future<List<CatalogServiceType>> adminServiceTypes() async {
    final data = await _send('GET', '/api/v1/admin/service-types');
    final raw = data['serviceTypes'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map(
          (item) => CatalogServiceType.fromJson(item.cast<String, dynamic>()),
        )
        .toList();
  }

  Future<Map<String, dynamic>> updateServiceType({
    required int serviceTypeId,
    required String name,
    required String standardPrice,
    required bool isActive,
    String? description,
    int? intervalKm,
    int? intervalDays,
  }) => _send(
    'PATCH',
    '/api/v1/admin/service-types/$serviceTypeId',
    body: {
      'name': name,
      'standardPrice': standardPrice,
      'isActive': isActive,
      'description': ?description,
      'intervalKm': ?intervalKm,
      'intervalDays': ?intervalDays,
    },
  );

  // ── Formatting helpers ────────────────────────────────────────────────────

  static String? _formatWhen(Object? iso) {
    if (iso is! String || iso.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return null;
    final local = parsed.toUtc().add(ApiConfig.serviceCenterUtcOffset);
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
    final period = local.hour >= 12 ? 'PM' : 'AM';
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    return '${months[local.month - 1]} ${local.day}, $hour:$minute $period';
  }

  static int _bestIndex(List<double> values) {
    var index = 0;
    for (var i = 1; i < values.length; i++) {
      if (values[i] > values[index]) index = i;
    }
    return index;
  }
}

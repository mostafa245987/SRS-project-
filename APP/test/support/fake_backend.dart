import 'dart:async';
import 'dart:convert';

import 'package:drivecare/api/drivecare_api.dart';
import 'package:drivecare/app_state.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

typedef ChatResponder = Future<http.Response> Function(http.Request request);

http.Response jsonResponse(Map<String, dynamic> body, [int status = 200]) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

/// In-memory stand-in for the AutoCare API. It records every call.
class FakeBackend {
  FakeBackend();

  bool offline = false;
  int loginStatus = 200;
  int chatStatus = 200;
  String role = 'CUSTOMER';
  ChatResponder? chatResponder;
  Future<http.Response> Function()? orderDetailsResponder;
  Map<String, dynamic>? orderDetails;
  int orderDetailsStatus = 200;

  // Role workspace controls
  int diagnosticsStatus = 200;
  int employeeUpdateStatus = 200;
  int employeeCreateStatus = 201;
  int cancelStatus = 200;
  int bookStatus = 201;
  String workStatus = 'PENDING';
  Future<http.Response> Function()? workResponder;
  List<Map<String, dynamic>> appointments = const [];
  final List<String> requestBodies = [];

  final List<String> calls = [];

  int get count => calls.length;

  int countOf(String method, String path) =>
      calls.where((call) => call == '$method $path').length;

  http.Client get client => MockClient((request) async {
    final path = request.url.path;
    calls.add('${request.method} $path');
    if (offline) throw const FakeNetworkError();

    if (path == '/api/v1/auth/login') {
      if (loginStatus != 200) {
        return jsonResponse({'error': 'Sign in failed.'}, loginStatus);
      }
      return jsonResponse({
        'token': 'token-${role.toLowerCase()}',
        'user': {
          'userId': 7,
          'username': 'owner',
          'role': role,
          'fullName': 'Mona Ali',
        },
      });
    }
    if (path == '/api/v1/customer/home') {
      return jsonResponse({
        'vehicle': {
          'vehicleId': 1,
          'plateNumber': 'ABC 8291',
          'make': 'Toyota',
          'model': 'Corolla',
          'modelYear': 2022,
          'currentOdometerKm': 48250,
        },
        'activeOrder': null,
        'upcomingAppointment': null,
      });
    }
    if (path == '/api/v1/customer/vehicles') {
      return jsonResponse({
        'vehicles': [
          {
            'vehicleId': 1,
            'plateNumber': 'ABC 8291',
            'make': 'Toyota',
            'model': 'Corolla',
            'modelYear': 2022,
            'currentOdometerKm': 48250,
          },
          {
            'vehicleId': 2,
            'plateNumber': 'XYZ 4410',
            'make': 'Honda',
            'model': 'Civic',
            'modelYear': 2021,
            'currentOdometerKm': 61420,
          },
        ],
      });
    }
    if (path == '/api/v1/appointments' && request.method == 'GET') {
      return jsonResponse({'appointments': appointments});
    }
    if (path == '/api/v1/appointments' && request.method == 'POST') {
      requestBodies.add(request.body);
      if (bookStatus != 201) {
        return jsonResponse({'error': 'Booking rejected'}, bookStatus);
      }
      return jsonResponse({
        'appointment': {
          'appointmentId': 88,
          'appointmentNumber': 'AP-2026-0088',
          'status': 'BOOKED',
          'requestedDateTime': '2026-12-20T10:00:00.000Z',
          'requestedServices': ['Oil change'],
          'vehicleId': 31,
          'customerId': 11,
        },
      }, 201);
    }
    if (path == '/api/v1/service-types') {
      return jsonResponse({
        'currency': 'EGP',
        'serviceTypes': [
          {
            'serviceTypeId': 1,
            'name': 'Oil change',
            'standardPrice': '850.00',
            'standardPriceCents': 85000,
          },
        ],
      });
    }
    if (path == '/api/v1/customer/notifications') {
      return jsonResponse({'notifications': []});
    }
    if (path == '/api/v1/ai/symptom-chat') {
      if (chatStatus != 200) {
        return jsonResponse({'error': 'Symptom chat unavailable'}, chatStatus);
      }
      final responder = chatResponder;
      if (responder != null) return responder(request);
      return jsonResponse({
        'reply': 'Preliminary guidance only.',
        'language': 'en',
        'urgentSafetyWarning': false,
        'safetyNotice': null,
        'possibleCauses': ['Brake pad wear'],
        'followUpQuestions': ['Does it happen while moving?'],
        'suggestedBookingSummary': 'Inspect front brakes',
      });
    }
    if (path == '/api/v1/technician/orders') {
      return jsonResponse({
        'orders': [
          {
            'serviceOrderId': 142,
            'orderNumber': 'SO-2026-0142',
            'status': workStatus == 'PENDING' ? 'PENDING' : 'IN_SERVICE',
            'plateNumber': 'ABC 8291',
            'vehicleName': '2022 Toyota Corolla',
            'reportedProblem': 'Squeal from the front when braking.',
            'estimatedCompletion': '2026-12-14T14:30:00.000Z',
            'estimateApproved': true,
            'allowedNextStatuses': ['IN_SERVICE'],
          },
          {
            'serviceOrderId': 121,
            'orderNumber': 'SO-2026-0121',
            'status': 'COMPLETED',
            'plateNumber': 'JKL 9081',
            'vehicleName': '2019 Kia Sportage',
            'reportedProblem': 'AC not cooling.',
            'estimateApproved': true,
            'allowedNextStatuses': <String>[],
          },
        ],
      });
    }
    if (path.startsWith('/api/v1/technician/orders/') &&
        path.endsWith('/work')) {
      final responder = workResponder;
      if (responder != null) return responder();
      return jsonResponse({
        'order': {
          'serviceOrderId': 142,
          'orderNumber': 'SO-2026-0142',
          'status': workStatus,
          'plateNumber': 'ABC 8291',
          'vehicleName': '2022 Toyota Corolla',
          'reportedProblem': 'Squeal from the front when braking.',
          'estimatedCompletion': '2026-12-14T14:30:00.000Z',
          'canEditWork': workStatus == 'IN_SERVICE',
        },
        'items': [
          {
            'itemId': 501,
            'serviceName': 'Brake service',
            'quantity': '1',
            'workStatus': 'PLANNED',
            'laborMinutes': 90,
            'workNotes': null,
          },
        ],
        'workLogs': [
          {
            'workLogId': 9001,
            'activityDescription': 'Inspected front brakes.',
            'diagnosticResult': null,
            'createdAt': '2026-12-14T09:10:00.000Z',
            'technicianName': 'Omar Samir',
          },
        ],
      });
    }
    if (path.startsWith('/api/v1/technician/orders/') &&
        path.endsWith('/work-logs')) {
      requestBodies.add(request.body);
      return jsonResponse({
        'workLog': {'workLogId': 9002, 'activityDescription': 'Saved'},
      }, 201);
    }
    if (path.startsWith('/api/v1/technician/orders/') &&
        path.endsWith('/status')) {
      requestBodies.add(request.body);
      workStatus = 'IN_SERVICE';
      return jsonResponse({'order': {'status': 'IN_SERVICE'}});
    }
    if (path.contains('/items/')) {
      requestBodies.add(request.body);
      return jsonResponse({'item': {'workStatus': 'IN_PROGRESS'}});
    }
    if (path.startsWith('/api/v1/technician/diagnostics-demo/')) {
      if (diagnosticsStatus != 200) {
        return jsonResponse({'code': 'DIAGNOSTICS_UNAVAILABLE'}, diagnosticsStatus);
      }
      if (request.method == 'GET') {
        return jsonResponse({
          'fields': [
            {'name': 'Engine speed', 'unit': 'rpm', 'min': 0, 'max': 9000},
            {'name': 'Coolant temp', 'unit': 'C', 'min': -60, 'max': 300},
          ],
          'fixtures': [
            {
              'id': 'fictional_01',
              'readings': {'Engine speed': 1800, 'Coolant temp': 92},
            },
          ],
          'fictionalOnly': true,
        });
      }
      requestBodies.add(request.body);
      return jsonResponse({
        'classId': 1,
        'scores': [0.1, 0.7, 0.1, 0.1],
        'fictionalOnly': true,
      });
    }
    if (path == '/api/v1/advisor/orders') {
      return jsonResponse({
        'orders': [
          {
            'serviceOrderId': 144,
            'orderNumber': 'SO-2026-0144',
            'status': 'PENDING',
            'customerId': 11,
            'customerName': 'Mona Ali',
            'vehicleId': 31,
            'plateNumber': 'LMN 7712',
            'vehicleName': '2023 Nissan Sunny',
            'odometerInKm': 21400,
            'reportedProblem': 'Engine light on.',
            'estimateApproved': false,
            'assignedTechnician': null,
          },
          {
            'serviceOrderId': 142,
            'orderNumber': 'SO-2026-0142',
            'status': 'IN_SERVICE',
            'customerId': 12,
            'customerName': 'Alex Hassan',
            'vehicleId': 32,
            'plateNumber': 'ABC 8291',
            'vehicleName': '2022 Toyota Corolla',
            'odometerInKm': 48250,
            'reportedProblem': 'Brake squeal.',
            'estimateApproved': true,
            'assignedTechnician': {
              'employeeId': 3,
              'fullName': 'Omar Samir',
            },
          },
        ],
      });
    }
    if (path == '/api/v1/advisor/technicians') {
      return jsonResponse({
        'technicians': [
          {'employeeId': 3, 'userId': 3, 'username': 'omar', 'fullName': 'Omar Samir'},
          {'employeeId': 4, 'userId': 4, 'username': 'nour', 'fullName': 'Nour Fathy'},
        ],
      });
    }
    if (path.startsWith('/api/v1/service-orders/') &&
        path.endsWith('/assignment')) {
      requestBodies.add(request.body);
      return jsonResponse({'order': {'status': 'PENDING'}});
    }
    if (path.startsWith('/api/v1/service-orders/') &&
        path.endsWith('/estimated-completion')) {
      requestBodies.add(request.body);
      return jsonResponse({'serviceOrder': {'estimatedCompletion': null}});
    }
    if (path.startsWith('/api/v1/service-orders/') &&
        (path.endsWith('/complete') || path.endsWith('/resume'))) {
      return jsonResponse({'order': {'status': 'COMPLETED'}});
    }
    if (path.startsWith('/api/v1/service-orders/') && path.endsWith('/cancel')) {
      requestBodies.add(request.body);
      if (cancelStatus != 200) {
        return jsonResponse({'error': 'Cannot cancel'}, cancelStatus);
      }
      return jsonResponse({'order': {'status': 'CANCELLED'}});
    }
    if (path == '/api/v1/advisor/customers') {
      return jsonResponse({
        'customers': [
          {
            'customerId': 11,
            'fullName': 'Mona Ali',
            'phone': '0100 111 2233',
            'email': 'mona@example.com',
            'address': 'Nasr City',
            'isActive': true,
            'hasLogin': true,
            'username': 'mona',
            'vehicles': [
              {
                'vehicleId': 31,
                'plateNumber': 'LMN 7712',
                'vin': 'JN1CAM7E1LM000111',
                'make': 'Nissan',
                'model': 'Sunny',
                'modelYear': 2023,
                'currentOdometerKm': 21400,
              },
            ],
          },
          {
            'customerId': 13,
            'fullName': 'Sara Adel',
            'phone': '0155 778 9900',
            'isActive': false,
            'hasLogin': false,
            'vehicles': <Map<String, dynamic>>[],
          },
        ],
      });
    }
    if (path.startsWith('/api/v1/advisor/customers/') &&
        path.endsWith('/deactivate')) {
      return jsonResponse({'customer': {'customerId': 11, 'isActive': false}});
    }
    if (path.startsWith('/api/v1/advisor/customers/')) {
      requestBodies.add(request.body);
      return jsonResponse({'customer': {'customerId': 11, 'isActive': true}});
    }
    if (path == '/api/v1/parts' || path == '/api/v1/admin/parts') {
      if (request.method == 'GET') {
        return jsonResponse({
          'parts': [
            {
              'partId': 1,
              'partNumber': 'BRK-PAD-001',
              'name': 'Front ceramic brake pad set',
              'unitPrice': '1450.00',
              'quantityInStock': 0,
              'reorderLevel': 5,
            },
            {
              'partId': 2,
              'partNumber': 'OIL-FLT-114',
              'name': 'Oil filter',
              'unitPrice': '180.00',
              'quantityInStock': 24,
              'reorderLevel': 6,
            },
          ],
        });
      }
      requestBodies.add(request.body);
      return jsonResponse({
        'part': {
          'partId': 9,
          'partNumber': 'BAT-70A',
          'name': 'Battery 70 Ah',
          'unitPrice': '3200.00',
          'quantityInStock': 4,
          'reorderLevel': 2,
        },
      }, 201);
    }
    if (path.startsWith('/api/v1/advisor/parts/') &&
        path.endsWith('/restock')) {
      requestBodies.add(request.body);
      return jsonResponse({
        'part': {
          'partId': 1,
          'partNumber': 'BRK-PAD-001',
          'name': 'Front ceramic brake pad set',
          'unitPrice': '1450.00',
          'quantityInStock': 10,
          'reorderLevel': 5,
        },
      });
    }
    if (path.startsWith('/api/v1/service-orders/') &&
        path.endsWith('/parts')) {
      if (request.method == 'GET') {
        return jsonResponse({
          'serviceOrderId': 142,
          'orderStatus': 'IN_SERVICE',
          'parts': [
            {
              'partUsageId': 3,
              'partId': 1,
              'partNumber': 'BRK-PAD-001',
              'partName': 'Front ceramic brake pad set',
              'quantityRequested': 1,
              'quantityUsed': 0,
              'status': 'AVAILABLE',
              'currentStock': 4,
            },
          ],
        });
      }
      requestBodies.add(request.body);
      return jsonResponse({'partUsageId': 4}, 201);
    }
    if (path == '/api/v1/admin/overview') {
      return jsonResponse({
        'statusCounts': {
          'PENDING': 4,
          'IN_SERVICE': 3,
          'WAITING_FOR_PARTS': 2,
          'COMPLETED': 6,
          'DELIVERED': 11,
          'CANCELLED': 1,
        },
        'overdueOrders': [
          {
            'serviceOrderId': 143,
            'orderNumber': 'SO-2026-0143',
            'status': 'WAITING_FOR_PARTS',
            'customerName': 'Sara Adel',
            'vehicleName': '2021 Honda Civic',
            'estimatedCompletion': '2026-12-13T17:00:00.000Z',
          },
        ],
        'lowStockParts': [
          {
            'partId': 8,
            'partNumber': 'BP-1140',
            'name': 'Front brake pad set',
            'unitPrice': '600.00',
            'quantityInStock': 2,
            'reorderLevel': 6,
          },
        ],
      });
    }
    if (path == '/api/v1/admin/employees' && request.method == 'GET') {
      return jsonResponse({
        'employees': [
          {
            'employeeId': 1,
            'userId': 7,
            'username': 'owner',
            'fullName': 'Mona Ali',
            'role': 'ADMIN',
            'email': 'admin@example.com',
            'isActive': true,
          },
          {
            'employeeId': 2,
            'userId': 8,
            'username': 'mona.advisor',
            'fullName': 'Mona Adel',
            'role': 'SERVICE_ADVISOR',
            'email': 'mona.advisor@example.com',
            'isActive': true,
          },
          {
            'employeeId': 3,
            'userId': 3,
            'username': 'omar',
            'fullName': 'Omar Samir',
            'role': 'TECHNICIAN',
            'email': 'omar@example.com',
            'isActive': true,
          },
        ],
      });
    }
    if (path == '/api/v1/admin/employees') {
      if (employeeCreateStatus != 201) {
        return jsonResponse({'error': 'Rejected'}, employeeCreateStatus);
      }
      requestBodies.add(request.body);
      return jsonResponse({
        'employee': {
          'employeeId': 9,
          'userId': 90,
          'username': 'new.staff',
          'fullName': 'New Staff',
          'role': 'TECHNICIAN',
          'email': 'new@example.com',
          'isActive': true,
        },
      }, 201);
    }
    if (path.startsWith('/api/v1/admin/employees/')) {
      if (employeeUpdateStatus != 200) {
        return jsonResponse({'error': 'Rejected'}, employeeUpdateStatus);
      }
      requestBodies.add(request.body);
      return jsonResponse({
        'employee': {
          'employeeId': 3,
          'fullName': 'Omar Samir',
          'role': 'TECHNICIAN',
          'isActive': true,
        },
      });
    }
    if (path == '/api/v1/admin/service-types') {
      return jsonResponse({
        'serviceTypes': [
          {
            'serviceTypeId': 1,
            'name': 'Oil change',
            'standardPrice': '850.00',
            'isActive': true,
          },
          {
            'serviceTypeId': 4,
            'name': 'Wheel alignment',
            'standardPrice': '600.00',
            'isActive': false,
          },
        ],
      });
    }
    if (path.startsWith('/api/v1/admin/service-types/')) {
      requestBodies.add(request.body);
      return jsonResponse({'serviceType': {'serviceTypeId': 1}});
    }
    if (path.startsWith('/api/v1/vehicles/') && path.endsWith('/history')) {
      return jsonResponse({
        'history': [
          {
            'serviceOrderId': 104,
            'orderNumber': 'SO-2026-0104',
            'status': 'DELIVERED',
            'receivedAt': '2026-09-02T09:00:00.000Z',
            'total': '1850.00',
            'services': ['Brake fluid flush'],
            'odometerInKm': 43100,
          },
        ],
      });
    }
    if (path.startsWith('/api/v1/service-orders/') &&
        path.endsWith('/details')) {
      final responder = orderDetailsResponder;
      if (responder != null) return responder();
      if (orderDetailsStatus != 200) {
        return jsonResponse({'error': 'Not found'}, orderDetailsStatus);
      }
      return jsonResponse(orderDetails ?? emptyOrderDetails());
    }
    if (path.endsWith('/estimate/decision')) {
      return jsonResponse({
        'estimate': {
          'versionNumber': 1,
          'versionHash': 'hash',
          'currency': 'EGP',
          'total': '100.00',
          'servicesSubtotal': '100.00',
          'partsSubtotal': '0.00',
          'items': [],
          'currentDecision': {'decision': 'APPROVED'},
        },
      });
    }
    return jsonResponse({'error': 'Not found'}, 404);
  });

  DriveCareApi api() =>
      DriveCareApi(baseUrl: 'http://127.0.0.1:3000', client: client);

  Future<AppState> signIn() async {
    final state = AppState(api: api());
    final error = await state.signInWithCredentials(
      username: 'owner',
      password: 'secret12',
    );
    if (error != null) throw StateError('Sign-in failed in test setup: $error');
    return state;
  }
}

class FakeNetworkError implements Exception {
  const FakeNetworkError();
}

Map<String, dynamic> emptyOrderDetails({
  String status = 'IN_SERVICE',
  Map<String, dynamic>? estimate,
}) => {
  'order': {
    'serviceOrderId': 142,
    'orderNumber': 'SO-2026-0142',
    'status': status,
    'statusSummary': 'Front brakes being serviced.',
    'reportedProblem': 'Squeal from the front when braking.',
    'estimatedCompletion': '2026-12-14T14:30:00.000Z',
    'vehicle': {
      'plateNumber': 'ABC 8291',
      'make': 'Toyota',
      'model': 'Corolla',
      'modelYear': 2022,
      'currentOdometerKm': 48250,
    },
    'internal': {
      'work_logs': ['SECRET WORK LOG'],
      'inspection_findings': 'SECRET FINDINGS',
      'notes': 'SECRET NOTE',
    },
  },
  'estimate': estimate,
};

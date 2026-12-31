import 'dart:convert';

import 'package:drivecare/api/drivecare_api.dart';
import 'package:drivecare/api/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _origin = 'http://127.0.0.1:3000';

http.Response _loginOk({String role = 'CUSTOMER', String name = 'Mona Ali'}) =>
    http.Response(
      jsonEncode({
        'token': 'jwt-token',
        'user': {
          'userId': 7,
          'username': 'owner',
          'role': role,
          'fullName': name,
        },
      }),
      200,
    );

Future<DriveCareApi> _signedIn(
  Future<http.Response> Function(http.Request request) handler,
) async {
  final api = DriveCareApi(
    baseUrl: _origin,
    client: MockClient((request) async {
      if (request.url.path == '/api/v1/auth/login') return _loginOk();
      return handler(request);
    }),
  );
  await api.login(username: 'owner', password: 'secret12');
  return api;
}

void main() {
  test('login stores the session and role from the API', () async {
    late Map<String, dynamic> sent;
    final api = DriveCareApi(
      baseUrl: _origin,
      client: MockClient((request) async {
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        return _loginOk();
      }),
    );

    final session = await api.login(username: ' owner ', password: 'secret12');

    expect(sent, {'username': 'owner', 'password': 'secret12'});
    expect(session.token, 'jwt-token');
    expect(session.userId, 7);
    expect(session.role, UserRole.customer);
    expect(session.fullName, 'Mona Ali');
    expect(api.hasSession, isTrue);
  });

  test('customer home parses vehicle, active order and appointment', () async {
    late String authHeader;
    final api = await _signedIn((request) async {
      authHeader = request.headers['Authorization'] ?? '';
      return http.Response(
        jsonEncode({
          'vehicle': {
            'vehicleId': 3,
            'plateNumber': 'ABC 4821',
            'make': 'Toyota',
            'model': 'Corolla',
            'modelYear': 2022,
            'currentOdometerKm': 48250,
          },
          'activeOrder': {
            'serviceOrderId': 12,
            'orderNumber': 'SO-2026-0142',
            'status': 'IN_SERVICE',
            'statusSummary': 'Front brakes being serviced',
            'estimatedCompletion': '2026-12-14T14:30:00.000Z',
          },
          'upcomingAppointment': {
            'appointmentId': 5,
            'appointmentNumber': 'APT-2026-0087',
            'requestedDateTime': '2026-12-15T08:00:00.000Z',
            'requestedServices': ['Engine Oil & Filter'],
          },
        }),
        200,
      );
    });

    final home = await api.customerHome();

    expect(authHeader, 'Bearer jwt-token');
    expect(home.vehicle?.displayName, '2022 Toyota Corolla');
    expect(home.vehicle?.currentOdometerKm, 48250);
    expect(home.activeOrder?.status, JobStatus.inService);
    expect(home.activeOrder?.estimatedCompletionLabel, contains('4:30 PM'));
    expect(home.upcomingAppointment?.requestedServices, [
      'Engine Oil & Filter',
    ]);
  });

  test('booking sends the appointment body the API expects', () async {
    late Map<String, dynamic> sent;
    final api = await _signedIn((request) async {
      sent = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({
          'appointment': {
            'appointmentId': 9,
            'appointmentNumber': 'APT-2026-0099',
            'status': 'BOOKED',
            'requestedDateTime': sent['requestedDatetime'],
            'services': [
              {'serviceTypeId': 2, 'name': 'Oil Change'},
            ],
          },
        }),
        201,
      );
    });

    final appointment = await api.bookAppointment(
      vehicleId: 3,
      whenUtc: DateTime.utc(2026, 12, 15, 8),
      problemDescription: 'Noise from the front',
      serviceTypeIds: [2],
    );

    expect(sent['vehicleId'], 3);
    expect(sent['requestedDatetime'], '2026-12-15T08:00:00.000Z');
    expect(sent['serviceTypeIds'], [2]);
    expect(appointment.appointmentNumber, 'APT-2026-0099');
    expect(appointment.requestedServices, ['Oil Change']);
  });

  test('symptom chat returns causes and follow-up questions', () async {
    late Map<String, dynamic> sent;
    final api = await _signedIn((request) async {
      sent = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({
          'reply': 'قد تكون قطع الفرامل مستهلكة.',
          'language': 'ar',
          'urgentSafetyWarning': false,
          'safetyNotice': null,
          'possibleCauses': ['تيل الفرامل'],
          'followUpQuestions': ['متى بدأ الصوت؟'],
          'suggestedBookingSummary': null,
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final reply = await api.askAutoCare(
      language: 'ar',
      message: 'صرير عند الفرملة',
      vehicleId: 3,
    );

    expect(sent['language'], 'ar');
    expect(sent['vehicleId'], 3);
    expect(reply.reply, isNotEmpty);
    expect(reply.possibleCauses, ['تيل الفرامل']);
    expect(reply.followUpQuestions, ['متى بدأ الصوت؟']);
    expect(reply.urgent, isFalse);
  });

  test('a stopped server raises an offline error', () async {
    final api = DriveCareApi(
      baseUrl: _origin,
      client: MockClient((_) async => throw const StubSocketError()),
    );
    expect(
      () => api.login(username: 'u', password: 'secret12'),
      throwsA(
        isA<ApiException>().having((error) => error.offline, 'offline', isTrue),
      ),
    );
  });
}

class StubSocketError implements Exception {
  const StubSocketError();
}

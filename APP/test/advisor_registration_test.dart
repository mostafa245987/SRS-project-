import 'dart:convert';

import 'package:car_maintenance_app/src/app/advisor_intake_screen.dart';
import 'package:car_maintenance_app/src/storage/auth_repository.dart';
import 'package:car_maintenance_app/src/storage/service_order_repository.dart';
import 'package:car_maintenance_app/src/utils/app_enums.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets(
    'register, find owner without a car, add vehicle and check in once',
    (tester) async {
      bool edited = false, booked = false, deactivated = false;
      final vehicles = <Map<String, dynamic>>[];
      final orders = <Map<String, dynamic>>[];
      final customer = {
        'customerId': 72,
        'fullName': 'Demo Owner',
        'phone': '01000001234',
        'vehicles': vehicles,
      };
      final client = MockClient((r) async {
        expect(r.headers['Authorization'], 'Bearer advisor');
        http.Response reply(Object data, [int status = 200]) =>
            http.Response(jsonEncode(data), status);
        final payload = r.body.isEmpty ? null : jsonDecode(r.body);
        switch ('${r.method} ${r.url.path}') {
          case 'GET /api/v1/advisor/intake-options':
            return reply({
              'customers': [if (vehicles.isNotEmpty && !deactivated) customer],
            });
          case 'GET /api/v1/advisor/orders':
            return reply({'orders': orders});
          case 'POST /api/v1/advisor/customers':
            expect(payload, {'fullName': 'Demo Owner', 'phone': '01000001234'});
            return reply({'customer': customer}, 201);
          case 'GET /api/v1/advisor/customers':
            expect(r.url.queryParameters['q'], '01000001234');
            return reply({
              'customers': [
                customer,
                {...customer, 'fullName': 'Inactive', 'isActive': false},
              ],
            });
          case 'POST /api/v1/advisor/customers/72/vehicles':
            expect(payload, {
              'make': 'Honda',
              'model': 'City',
              'modelYear': 2022,
              'plateNumber': 'NEW 72',
              'currentOdometerKm': 14500,
            });
            vehicles.add({...payload as Map<String, dynamic>, 'vehicleId': 93});
            return reply({'vehicle': vehicles.single}, 201);
          case 'PATCH /api/v1/advisor/customers/72':
            expect(payload['phone'], '01000001234');
            expect(payload['fullName'], 'New Owner');
            edited = true;
            customer['fullName'] = 'New Owner';
            return reply({'customer': customer});
          case 'POST /api/v1/advisor/customers/72/deactivate':
            deactivated = true;
            return reply({'isActive': false});
          case 'GET /api/v1/vehicles/93/history':
            return reply({'history': []});
          case 'GET /api/v1/service-types':
            return reply({
              'serviceTypes': [
                {'serviceTypeId': 7, 'name': 'Oil'},
              ],
            });
          case 'GET /api/v1/appointments':
            return reply({'appointments': []});
          case 'POST /api/v1/appointments':
            expect(payload['vehicleId'], 93);
            expect(payload['serviceTypeIds'], [7]);
            booked = true;
            return reply({
              'appointment': {'appointmentNumber': 'A-1'},
            }, 201);
          case 'POST /api/v1/service-orders':
            expect(r.headers['Idempotency-Key'], isNotEmpty);
            expect(payload['customerId'], 72);
            expect(payload['vehicleId'], 93);
            expect(payload['odometerInKm'], 14500);
            expect(payload['reportedProblem'], 'Rattle');
            orders.add({
              ...payload as Map<String, dynamic>,
              'serviceOrderId': 99,
              'orderNumber': 'SO-2026-0099',
              'customerName': 'Demo Owner',
              'vehicleName': '2022 Honda City',
              'plateNumber': 'NEW 72',
              'status': 'PENDING',
              'receivedAt': '2026-12-12T10:00:00Z',
            });
            return reply(orders.single, 201);
          default:
            fail('Unexpected request $r');
        }
      });
      await tester.pumpWidget(
        MaterialApp(
          home: AdvisorIntakeScreen(
            session: const AuthSession(
              token: 'advisor',
              userId: 1,
              username: 'advisor1',
              role: UserRole.serviceAdvisor,
              fullName: 'Sara',
            ),
            repository: ServiceOrderRepository(
              client: client,
              baseUrl: 'http://localhost',
            ),
            onSignOut: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String text) async {
        final item = find.text(text);
        await tester.ensureVisible(item);
        await tester.tap(item);
        await tester.pumpAndSettle();
      }

      Future<void> enter(String id, String value) async {
        final field = find.byKey(Key('intake_$id'));
        await tester.ensureVisible(field);
        await tester.enterText(field, value);
      }

      await tap('Register customer');
      await enter('name', 'Demo Owner');
      await enter('phone', '01000001234');
      await tap('Save customer');
      expect(find.text('Demo Owner (#72)'), findsWidgets);
      await tap('Find customer');
      await enter('query', '01000001234');
      await tap('Search');
      expect(find.text('Inactive'), findsNothing);
      await tap('Demo Owner');
      await tap('Add vehicle');
      await enter('plate', 'NEW 72');
      await enter('make', 'Honda');
      await enter('model', 'City');
      await enter('year', '2022');
      await enter('km', '-1');
      await tap('Save vehicle');
      expect(vehicles, isEmpty);
      await enter('km', '14500');
      await tap('Save vehicle');
      expect(find.text('14500'), findsOneWidget);
      await tap('Edit customer');
      await enter('name', 'New Owner');
      await tap('Save changes');
      expect(edited, isTrue);
      await tap('Vehicle history');
      expect(find.textContaining('No past service'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap('Book appointment');
      await tap('Oil');
      await tester.enterText(
        find.byKey(const Key('booking_problem_field')),
        'Service',
      );
      await tap('Book Service');
      expect(booked, isTrue);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('advisor_problem_field')),
        'Rattle',
      );
      final submit = find.byKey(const Key('advisor_create_order_button'));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(orders, hasLength(1));
      expect(find.byKey(const Key('advisor_created_banner')), findsOneWidget);
      expect(find.textContaining('SO-2026-0099'), findsWidgets);
      await tap('Deactivate');
      await tester.tap(find.widgetWithText(FilledButton, 'Deactivate'));
      await tester.pumpAndSettle();
      expect(deactivated, isTrue);
      expect(find.text('Edit customer'), findsNothing);
    },
  );
}

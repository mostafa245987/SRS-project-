import 'dart:convert';
import 'package:car_maintenance_app/src/app/advisor_intake_screen.dart';
import 'package:car_maintenance_app/src/app/customer_home_screen.dart';
import 'package:car_maintenance_app/src/storage/api_config.dart';
import 'package:car_maintenance_app/src/storage/auth_repository.dart';
import 'package:car_maintenance_app/src/storage/service_order_repository.dart';
import 'package:car_maintenance_app/src/styles/app_theme.dart';
import 'package:car_maintenance_app/src/utils/app_enums.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('Service center configured time zone (deterministic across machines)', () {
    test('near-midnight pickup crosses date boundary in service center TZ', () {
      const cairoOffset = Duration(hours: 2);
      final fixedNowUtc = DateTime.utc(2026, 12, 12, 20, 0); // 10:00 PM Cairo

      // 21:45 UTC = 11:45 PM Dec 12 in Cairo -> Today
      expect(
        ServiceOrderRepository.formatPickupEstimate(
          '2026-12-12T21:45:00.000Z',
          nowUtc: fixedNowUtc,
          serviceCenterOffset: cairoOffset,
        ),
        'Today, 11:45 PM',
      );

      // 22:15 UTC = 12:15 AM Dec 13 in Cairo -> Dec 13 (even though UTC is still Dec 12!)
      expect(
        ServiceOrderRepository.formatPickupEstimate(
          '2026-12-12T22:15:00.000Z',
          nowUtc: fixedNowUtc,
          serviceCenterOffset: cairoOffset,
        ),
        'Dec 13, 12:15 AM',
      );

      // Same UTC instant in a UTC-05:00 service center is still Today, 5:15 PM.
      expect(
        ServiceOrderRepository.formatPickupEstimate(
          '2026-12-12T22:15:00.000Z',
          nowUtc: fixedNowUtc,
          serviceCenterOffset: const Duration(hours: -5),
        ),
        'Today, 5:15 PM',
      );
    });

    test('toServiceCenterUtcIso converts wall-clock center time to UTC ISO', () {
      final utcIso = ServiceOrderRepository.toServiceCenterUtcIso(
        year: 2026,
        month: 12,
        day: 13,
        hour: 0,
        minute: 15,
        serviceCenterOffset: const Duration(hours: 2),
      );
      expect(utcIso, '2026-12-12T22:15:00.000Z');
    });

    testWidgets(
      'CustomerHomeScreen renders near-midnight UTC pickup in service center TZ',
      (tester) async {
        const session = AuthSession(
          token: 'cust-token',
          userId: 7,
          username: 'customerD',
          role: UserRole.customer,
          fullName: 'Laila Customer D',
        );

        final client = MockClient((_) async {
          return http.Response(
            jsonEncode({
              'vehicle': {
                'vehicleId': 4,
                'plateNumber': 'DEF 7712',
                'make': 'Nissan',
                'model': 'Sentra',
                'modelYear': 2023,
                'currentOdometerKm': 18620,
              },
              'activeOrder': {
                'serviceOrderId': 4,
                'orderNumber': 'SO-2026-0004',
                'status': 'PENDING',
                'estimatedCompletion': '2026-12-12T22:15:00.000Z',
                'statusSummary':
                    'Your vehicle is checked in and queued for service.',
                'waitingReasonLabel': null,
                'cancellationReason': null,
              },
              'upcomingAppointment': null,
            }),
            200,
          );
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: CustomerHomeScreen(
              mode: AppMode.live,
              session: session,
              repository: ServiceOrderRepository(
                client: client,
                baseUrl: 'http://127.0.0.1:3000',
                serviceCenterOffset: const Duration(hours: 2),
              ),
              onSignOut: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('SO-2026-0004'), findsOneWidget);
        // 22:15 UTC is 12:15 AM on Dec 13 in UTC+02:00 (deterministic regardless of host TZ).
        expect(find.textContaining('12:15 AM'), findsOneWidget);
      },
    );
  });

  group('AdvisorIntakeScreen widget workflow', () {
    testWidgets(
      'creates walk-in PENDING order with Idempotency-Key and displays new order ID',
      (tester) async {
        const session = AuthSession(
          token: 'adv-token',
          userId: 1,
          username: 'advisor1',
          role: UserRole.serviceAdvisor,
          fullName: 'Sara Advisor',
        );

        String? capturedIdempotencyKey;
        final createdOrders = <Map<String, dynamic>>[];

        final client = MockClient((request) async {
          if (request.method == 'GET' &&
              request.url.path == '/api/v1/advisor/intake-options') {
            return http.Response(
              jsonEncode({
                'customers': [
                  {
                    'customerId': 4,
                    'fullName': 'Laila Customer D',
                    'username': 'customerD',
                    'vehicles': [
                      {
                        'vehicleId': 4,
                        'plateNumber': 'DEF 7712',
                        'make': 'Nissan',
                        'model': 'Sentra',
                        'modelYear': 2023,
                        'currentOdometerKm': 18500,
                      },
                    ],
                  },
                ],
              }),
              200,
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/api/v1/advisor/orders') {
            return http.Response(jsonEncode({'orders': createdOrders}), 200);
          }
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/service-orders') {
            capturedIdempotencyKey = request.headers['Idempotency-Key'];
            final payload = jsonDecode(request.body) as Map<String, dynamic>;
            final order = {
              'serviceOrderId': 4,
              'orderNumber': 'SO-2026-0004',
              'status': 'PENDING',
              'customerId': 4,
              'customerName': 'Laila Customer D',
              'vehicleId': 4,
              'plateNumber': 'DEF 7712',
              'vehicleName': '2023 Nissan Sentra',
              'odometerInKm': payload['odometerInKm'],
              'reportedProblem': payload['reportedProblem'],
              'estimateApproved': null,
              'estimatedCompletion': payload['estimatedCompletion'],
              'receivedAt': '2026-12-12T14:00:00.000Z',
            };
            createdOrders.insert(0, order);
            return http.Response(jsonEncode(order), 201);
          }
          return http.Response(jsonEncode({'error': 'Not found'}), 404);
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: AdvisorIntakeScreen(
              session: session,
              repository: ServiceOrderRepository(
                client: client,
                baseUrl: 'http://127.0.0.1:3000',
                serviceCenterOffset: const Duration(hours: 2),
              ),
              nowUtcProvider: () => DateTime.utc(2026, 12, 12, 14, 0),
              onSignOut: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('advisor_odometer_field')),
          '18620',
        );
        await tester.enterText(
          find.byKey(const Key('advisor_problem_field')),
          'Engine vibration while idling',
        );

        final createBtn = find.byKey(const Key('advisor_create_order_button'));
        await tester.ensureVisible(createBtn);
        await tester.tap(createBtn);
        await tester.pumpAndSettle();

        expect(capturedIdempotencyKey, isNotNull);
        expect(capturedIdempotencyKey, isNotEmpty);
        expect(find.byKey(const Key('advisor_created_banner')), findsOneWidget);
        expect(find.textContaining('SO-2026-0004'), findsWidgets);
      },
    );
  });
}

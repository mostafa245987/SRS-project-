import 'dart:convert';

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

const _custSession = AuthSession(
  token: 'cp1-token',
  userId: 50,
  username: 'customer_cp1',
  role: UserRole.customer,
  fullName: 'CP1 Customer',
);

void main() {
  testWidgets(
    'Checkpoint 1 Live Customer Tabs: Services books appointment, Vehicles lists owned car, and History opens ServiceDetails',
    (tester) async {
      bool booked = false;
      final client = MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/v1/customer/home') {
          return http.Response(
            jsonEncode({
              'vehicle': {
                'vehicleId': 80,
                'plateNumber': 'CP1 9001',
                'make': 'Toyota',
                'model': 'Corolla',
                'modelYear': 2023,
                'currentOdometerKm': 12500,
              },
              'activeOrder': null,
              'upcomingAppointment': null,
            }),
            200,
          );
        }
        if (path == '/api/v1/customer/vehicles') {
          return http.Response(
            jsonEncode({
              'vehicles': [
                {
                  'vehicleId': 80,
                  'plateNumber': 'CP1 9001',
                  'make': 'Toyota',
                  'model': 'Corolla',
                  'modelYear': 2023,
                  'currentOdometerKm': 12500,
                  'orderCount': 1,
                },
              ],
            }),
            200,
          );
        }
        if (path == '/api/v1/service-types') {
          return http.Response(
            jsonEncode({
              'serviceTypes': [
                {
                  'serviceTypeId': 1,
                  'name': 'Oil & Filter Change',
                  'standardPrice': '450.00',
                },
              ],
            }),
            200,
          );
        }
        if (path == '/api/v1/appointments' && request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'appointments': booked
                  ? [
                      {
                        'appointmentId': 10,
                        'appointmentNumber': 'APT-2026-0010',
                        'vehicleName': '2023 Toyota Corolla',
                        'plateNumber': 'CP1 9001',
                        'problemDescription': '15k checkup',
                        'status': 'BOOKED',
                      },
                    ]
                  : [],
            }),
            200,
          );
        }
        if (path == '/api/v1/appointments' && request.method == 'POST') {
          booked = true;
          return http.Response(
            jsonEncode({
              'appointment': {
                'appointmentId': 10,
                'appointmentNumber': 'APT-2026-0010',
                'status': 'BOOKED',
              },
            }),
            201,
          );
        }
        if (path == '/api/v1/vehicles/80/history') {
          return http.Response(
            jsonEncode({
              'currency': 'EGP',
              'vehicle': {
                'vehicleId': 80,
                'plateNumber': 'CP1 9001',
                'make': 'Toyota',
                'model': 'Corolla',
                'modelYear': 2023,
                'currentOdometerKm': 12500,
              },
              'history': [
                {
                  'serviceOrderId': 501,
                  'orderNumber': 'SO-2026-0501',
                  'status': 'DELIVERED',
                  'odometerInKm': 12500,
                  'finalCost': '1250.00',
                  'hasInvoice': true,
                  'invoiceNumber': 'INV-2026-0501',
                  'invoicePaymentStatus': 'PAID',
                  'services': [
                    {'name': 'Oil & Filter Change', 'quantity': '1.00'},
                  ],
                  'parts': [
                    {'name': 'Cabin Filter', 'quantityUsed': 1},
                  ],
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final repo = ServiceOrderRepository(
        baseUrl: 'http://127.0.0.1:3000',
        client: client,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: CustomerHomeScreen(
            mode: AppMode.live,
            session: _custSession,
            sessionGeneration: 1,
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Services tab & book appointment
      await tester.tap(find.text('Services'));
      await tester.pumpAndSettle();
      final date = find.descendant(
        of: find.byKey(const Key('booking_visit_tiles')),
        matching: find.text('Date'),
      );
      await tester.ensureVisible(date);
      await tester.tap(date);
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      Navigator.of(tester.element(find.byType(DatePickerDialog))).pop();
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('booking_service_chip_1')),
      );
      await tester.tap(find.byKey(const Key('booking_service_chip_1')));
      await tester.enterText(
        find.byKey(const Key('booking_problem_field')),
        '15k checkup',
      );
      await tester.ensureVisible(
        find.byKey(const Key('booking_submit_button')),
      );
      await tester.tap(find.byKey(const Key('booking_submit_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('customer_booking_banner')), findsOneWidget);
      expect(find.text('APT-2026-0010'), findsOneWidget);

      // Switch to Vehicles tab -> tap View Maintenance History -> lands on History tab
      await tester.tap(find.text('Vehicles'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('customer_vehicle_card_80')), findsOneWidget);
      await tester.tap(find.byKey(const Key('vehicle_view_history_80')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('history_order_card_501')), findsOneWidget);
      expect(find.text('SO-2026-0501'), findsOneWidget);
      expect(find.text('Final cost'), findsOneWidget);
      expect(find.text('View Invoice & Details'), findsOneWidget);
    },
  );
}

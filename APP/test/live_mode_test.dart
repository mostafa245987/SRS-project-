import 'dart:convert';
import 'package:car_maintenance_app/src/app/app.dart';
import 'package:car_maintenance_app/src/app/customer_home_screen.dart';
import 'package:car_maintenance_app/src/app/technician_orders_screen.dart';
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
  group('Phase 1 live mode & demo mode isolation', () {
    testWidgets('App starts on LoginScreen and isolates Demo Mode behind explicit button', (
      tester,
    ) async {
      await tester.pumpWidget(const CarMaintenanceApp());

      expect(find.byKey(const Key('login_username_field')), findsOneWidget);
      expect(find.byKey(const Key('open_demo_mode_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('open_demo_mode_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('demo_data_badge')), findsOneWidget);
      expect(find.byKey(const Key('demo_controls_button')), findsOneWidget);
    });

    testWidgets(
      'Live Customer Home renders API data without Demo badge and never falls back to mock on error',
      (tester) async {
        const session = AuthSession(
          token: 'test-token',
          userId: 4,
          username: 'customerA',
          role: UserRole.customer,
          fullName: 'Mostafa Customer A',
        );

        final okClient = MockClient((request) async {
          expect(request.headers['Authorization'], 'Bearer test-token');
          return http.Response(
            jsonEncode({
              'vehicle': {
                'vehicleId': 1,
                'plateNumber': 'ABC 4821',
                'make': 'Toyota',
                'model': 'Corolla',
                'modelYear': 2022,
                'currentOdometerKm': 48250,
              },
              'activeOrder': {
                'serviceOrderId': 1,
                'orderNumber': 'SO-2026-0001',
                'status': 'IN_SERVICE',
                'estimatedCompletion': '2026-12-12T16:30:00.000Z',
                'statusSummary': 'A technician is actively working on your vehicle.',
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
                client: okClient,
                baseUrl: 'http://127.0.0.1:3000',
              ),
              onSignOut: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('demo_data_badge')), findsNothing);
        expect(find.byKey(const Key('demo_controls_button')), findsNothing);
        expect(find.text('SO-2026-0001'), findsOneWidget);
        expect(find.text('In Service'), findsWidgets);

        // Now verify API error shows ErrorCard rather than silently falling back to mock data.
        final failClient = MockClient((_) async {
          return http.Response(jsonEncode({'error': 'Server unavailable'}), 503);
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: CustomerHomeScreen(
              key: const ValueKey('live-error-case'),
              mode: AppMode.live,
              session: session,
              repository: ServiceOrderRepository(
                client: failClient,
                baseUrl: 'http://127.0.0.1:3000',
              ),
              onSignOut: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('customer_home_error_card')), findsOneWidget);
        expect(find.text('SO-2026-0142'), findsNothing);
      },
    );

    testWidgets(
      'TechnicianOrdersScreen starts assigned PENDING order via PENDING -> IN_SERVICE only',
      (tester) async {
        const session = AuthSession(
          token: 'tech-token',
          userId: 2,
          username: 'tech1',
          role: UserRole.technician,
          fullName: 'Omar Technician',
        );

        final client = MockClient((request) async {
          if (request.method == 'GET' &&
              request.url.path == '/api/v1/technician/orders') {
            return http.Response(
              jsonEncode({
                'orders': [
                  {
                    'serviceOrderId': 1,
                    'orderNumber': 'SO-2026-0001',
                    'status': 'PENDING',
                    'plateNumber': 'ABC 4821',
                    'vehicleName': '2022 Toyota Corolla',
                    'reportedProblem': 'Periodic maintenance',
                    'estimatedCompletion': '2026-12-12T16:30:00.000Z',
                    'allowedNextStatuses': ['IN_SERVICE'],
                  },
                ],
              }),
              200,
            );
          }
          if (request.method == 'PATCH' &&
              request.url.path == '/api/v1/service-orders/1/status') {
            final payload = jsonDecode(request.body) as Map<String, dynamic>;
            expect(payload['newStatus'], 'IN_SERVICE');
            return http.Response(
              jsonEncode({
                'serviceOrderId': 1,
                'orderNumber': 'SO-2026-0001',
                'status': 'IN_SERVICE',
                'plateNumber': 'ABC 4821',
                'vehicleName': '2022 Toyota Corolla',
                'reportedProblem': 'Periodic maintenance',
                'estimatedCompletion': '2026-12-12T16:30:00.000Z',
                'allowedNextStatuses': [],
              }),
              200,
            );
          }
          return http.Response(jsonEncode({'error': 'Not found'}), 404);
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: TechnicianOrdersScreen(
              session: session,
              repository: ServiceOrderRepository(
                client: client,
                baseUrl: 'http://127.0.0.1:3000',
              ),
              onSignOut: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('tech_start_order_1')), findsOneWidget);

        await tester.tap(find.byKey(const Key('tech_start_order_1')));
        await tester.pumpAndSettle();

        expect(find.text('In Service'), findsOneWidget);
        expect(find.byKey(const Key('tech_start_order_1')), findsNothing);
      },
    );
  });
}

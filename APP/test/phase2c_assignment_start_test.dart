import 'dart:async';
import 'dart:convert';
import 'package:car_maintenance_app/src/app/advisor_intake_screen.dart';
import 'package:car_maintenance_app/src/app/technician_orders_screen.dart';
import 'package:car_maintenance_app/src/storage/auth_repository.dart';
import 'package:car_maintenance_app/src/storage/service_order_repository.dart';
import 'package:car_maintenance_app/src/styles/app_theme.dart';
import 'package:car_maintenance_app/src/utils/app_enums.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _advisorSession = AuthSession(
  token: 'adv-token',
  userId: 1,
  username: 'advisor1',
  role: UserRole.serviceAdvisor,
  fullName: 'Sara Advisor',
);

const _techSession = AuthSession(
  token: 'tech-token',
  userId: 2,
  username: 'tech1',
  role: UserRole.technician,
  fullName: 'Omar Technician',
);

void main() {
  group('Phase 2C Advisor Technician Assignment UI (FR-08)', () {
    testWidgets('assigns active technician to PENDING order via bottom sheet and updates card', (
      tester,
    ) async {
      Map<String, dynamic>? sentAssignBody;
      final client = MockClient((request) async {
        if (request.url.path == '/api/v1/advisor/intake-options') {
          return http.Response(jsonEncode({'customers': []}), 200);
        }
        if (request.url.path == '/api/v1/advisor/orders') {
          return http.Response(
            jsonEncode({
              'orders': [
                {
                  'serviceOrderId': 16,
                  'orderNumber': 'SO-2026-0016',
                  'status': 'PENDING',
                  'customerId': 5,
                  'customerName': 'Layla Customer E',
                  'vehicleId': 5,
                  'plateNumber': 'EGP 5520',
                  'vehicleName': '2022 Mazda 3',
                  'odometerInKm': 24150,
                  'reportedProblem': 'Brake check',
                  'estimateApproved': null,
                  'estimatedCompletion': '2026-12-13T16:30:00.000Z',
                  'assignedTechnician': null,
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/api/v1/advisor/technicians') {
          return http.Response(
            jsonEncode({
              'technicians': [
                {
                  'employeeId': 2,
                  'userId': 2,
                  'username': 'tech1',
                  'fullName': 'Omar Technician',
                },
              ],
            }),
            200,
          );
        }
        if (request.method == 'PUT' &&
            request.url.path == '/api/v1/service-orders/16/assignment') {
          sentAssignBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'serviceOrderId': 16,
              'orderNumber': 'SO-2026-0016',
              'status': 'PENDING',
              'customerId': 5,
              'customerName': 'Layla Customer E',
              'vehicleId': 5,
              'plateNumber': 'EGP 5520',
              'vehicleName': '2022 Mazda 3',
              'odometerInKm': 24150,
              'reportedProblem': 'Brake check',
              'estimateApproved': null,
              'estimatedCompletion': '2026-12-13T16:30:00.000Z',
              'assignedTechnician': {
                'employeeId': 2,
                'fullName': 'Omar Technician',
                'username': 'tech1',
                'assignedAt': '2026-12-12T18:00:00.000Z',
              },
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'error': 'Unexpected'}), 500);
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AdvisorIntakeScreen(
            session: _advisorSession,
            sessionGeneration: 1,
            repository: ServiceOrderRepository(
              client: client,
              baseUrl: 'http://127.0.0.1:3000',
            ),
            onSignOut: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Technician: Unassigned'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('advisor_assign_tech_16')));
      await tester.tap(find.byKey(const Key('advisor_assign_tech_16')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('assign_tech_option_2')), findsOneWidget);
      await tester.tap(find.byKey(const Key('assign_tech_option_2')));
      await tester.pumpAndSettle();

      expect(sentAssignBody?['technicianId'], 2);
      expect(find.text('Technician: Omar Technician'), findsOneWidget);
    });
  });

  group('Phase 2C Technician Approval-Readiness & Race Handling', () {
    testWidgets('shows Awaiting Customer Approval and disables Start when estimateApproved is false', (
      tester,
    ) async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'orders': [
              {
                'serviceOrderId': 16,
                'orderNumber': 'SO-2026-0016',
                'status': 'PENDING',
                'plateNumber': 'EGP 5520',
                'vehicleName': '2022 Mazda 3',
                'reportedProblem': 'Brake check',
                'estimatedCompletion': '2026-12-13T16:30:00.000Z',
                'estimateApproved': false,
                'allowedNextStatuses': [],
              },
            ],
          }),
          200,
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: TechnicianOrdersScreen(
            session: _techSession,
            sessionGeneration: 1,
            repository: ServiceOrderRepository(
              client: client,
              baseUrl: 'http://127.0.0.1:3000',
            ),
            onSignOut: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Awaiting Customer Approval'), findsOneWidget);
      final blockedBtn = tester.widget<FilledButton>(
        find.byKey(const Key('tech_start_blocked_16')),
      );
      expect(blockedBtn.onPressed, isNull);
    });

    testWidgets('refreshes cleanly when start returns 409 ESTIMATE_NOT_APPROVED (race with revision)', (
      tester,
    ) async {
      var listCalls = 0;
      final client = MockClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/api/v1/technician/orders') {
          listCalls++;
          return http.Response(
            jsonEncode({
              'orders': [
                {
                  'serviceOrderId': 16,
                  'orderNumber': 'SO-2026-0016',
                  'status': 'PENDING',
                  'plateNumber': 'EGP 5520',
                  'vehicleName': '2022 Mazda 3',
                  'reportedProblem': 'Brake check',
                  'estimatedCompletion': '2026-12-13T16:30:00.000Z',
                  'estimateApproved': listCalls == 1,
                  'allowedNextStatuses': listCalls == 1 ? ['IN_SERVICE'] : [],
                },
              ],
            }),
            200,
          );
        }
        if (request.method == 'PATCH' &&
            request.url.path == '/api/v1/service-orders/16/status') {
          return http.Response(
            jsonEncode({
              'code': 'ESTIMATE_NOT_APPROVED',
              'error':
                  'Customer approval on the latest price estimate is required before starting service.',
            }),
            409,
          );
        }
        return http.Response(jsonEncode({'error': 'Unexpected'}), 500);
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: TechnicianOrdersScreen(
            session: _techSession,
            sessionGeneration: 1,
            repository: ServiceOrderRepository(
              client: client,
              baseUrl: 'http://127.0.0.1:3000',
            ),
            onSignOut: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Estimate Approved — Ready to Start'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tech_start_order_16')));
      await tester.pumpAndSettle();

      expect(listCalls, 2);
      expect(find.text('Awaiting Customer Approval'), findsOneWidget);
      expect(find.byKey(const Key('tech_start_blocked_16')), findsOneWidget);
    });

    testWidgets('discards stale in-flight data AND stale error on TechnicianOrdersScreen after session switch', (
      tester,
    ) async {
      final dataCompleter = Completer<http.Response>();
      var activeGen = 1;
      var activeUid = 2;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: TechnicianOrdersScreen(
            session: _techSession,
            sessionGeneration: 1,
            isSessionActive: (g, u) => g == activeGen && u == activeUid,
            repository: ServiceOrderRepository(
              client: MockClient((_) => dataCompleter.future),
              baseUrl: 'http://127.0.0.1:3000',
            ),
            onSignOut: () {},
          ),
        ),
      );
      await tester.pump();

      activeGen = 2;
      activeUid = 99;
      dataCompleter.complete(
        http.Response(
          jsonEncode({
            'orders': [
              {
                'serviceOrderId': 99,
                'orderNumber': 'SO-LEAK-TECH',
                'status': 'PENDING',
                'plateNumber': 'LEAK 1',
                'vehicleName': 'Leak Car',
                'reportedProblem': 'Leak',
                'estimateApproved': true,
                'allowedNextStatuses': ['IN_SERVICE'],
              },
            ],
          }),
          200,
        ),
      );
      await tester.pump();
      expect(find.text('SO-LEAK-TECH'), findsNothing);

      // Now verify stale ERROR is also discarded
      final errCompleter = Completer<http.Response>();
      var activeGen2 = 3;
      var activeUid2 = 2;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: TechnicianOrdersScreen(
            key: const ValueKey('tech-err-race'),
            session: _techSession,
            sessionGeneration: 3,
            isSessionActive: (g, u) => g == activeGen2 && u == activeUid2,
            repository: ServiceOrderRepository(
              client: MockClient((_) => errCompleter.future),
              baseUrl: 'http://127.0.0.1:3000',
            ),
            onSignOut: () {},
          ),
        ),
      );
      await tester.pump();

      activeGen2 = 4;
      activeUid2 = 99;
      errCompleter.complete(
        http.Response(jsonEncode({'error': 'Stale tech boom'}), 500),
      );
      await tester.pump();
      expect(find.text('Stale tech boom'), findsNothing);
    });
  });
}

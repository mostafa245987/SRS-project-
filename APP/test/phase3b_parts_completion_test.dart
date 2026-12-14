import 'dart:async';
import 'dart:convert';
import 'package:car_maintenance_app/src/app/advisor_parts_screen.dart';
import 'package:car_maintenance_app/src/app/technician_order_work_screen.dart';
import 'package:car_maintenance_app/src/storage/auth_repository.dart';
import 'package:car_maintenance_app/src/storage/service_order_repository.dart';
import 'package:car_maintenance_app/src/styles/app_theme.dart';
import 'package:car_maintenance_app/src/utils/app_enums.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _techSession = AuthSession(
  token: 'tech-token',
  userId: 2,
  username: 'tech1',
  role: UserRole.technician,
  fullName: 'Omar Technician',
);

const _advSession = AuthSession(
  token: 'adv-token',
  userId: 1,
  username: 'advisor1',
  role: UserRole.serviceAdvisor,
  fullName: 'Sara Advisor',
);

void main() {
  group('Phase 3B Technician Parts & Completion UI (FR-10 / FR-11)', () {
    testWidgets(
      'WAITING_FOR_PARTS disables checklist and work log while keeping Cancel & Resume Service active; COMPLETED is strictly read-only',
      (tester) async {
        var orderStatus = 'WAITING_FOR_PARTS';
        var partStatus = 'AVAILABLE';
        var resumedCalled = false;

        final client = MockClient((request) async {
          if (request.url.path == '/api/v1/technician/orders/20/work') {
            return http.Response(
              jsonEncode({
                'order': {
                  'serviceOrderId': 20,
                  'orderNumber': 'SO-2026-0020',
                  'status': orderStatus,
                  'plateNumber': 'XYZ 2020',
                  'vehicleName': '2024 Kia Sportage',
                  'reportedProblem': 'Brake rotor replacement',
                  'estimatedCompletion': null,
                  'canEditWork': orderStatus == 'IN_SERVICE',
                },
                'items': [
                  {
                    'itemId': 301,
                    'serviceName': 'Brake Service',
                    'quantity': '1.00',
                    'workStatus': 'DONE',
                    'laborMinutes': 30,
                    'workNotes': 'Done',
                  },
                ],
                'workLogs': [],
              }),
              200,
            );
          }
          if (request.url.path == '/api/v1/service-orders/20/parts') {
            return http.Response(
              jsonEncode({
                'serviceOrderId': 20,
                'orderStatus': orderStatus,
                'parts': [
                  {
                    'partUsageId': 401,
                    'serviceOrderId': 20,
                    'partId': 5,
                    'partNumber': 'ROTOR-5',
                    'partName': 'Rear Brake Rotor',
                    'quantityRequested': 1,
                    'quantityUsed': partStatus == 'USED' ? 1 : 0,
                    'status': partStatus,
                    'currentStock': partStatus == 'USED' ? 0 : 2,
                  },
                ],
              }),
              200,
            );
          }
          if (request.url.path == '/api/v1/parts') {
            return http.Response(jsonEncode({'parts': []}), 200);
          }
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/service-orders/20/resume') {
            resumedCalled = true;
            orderStatus = 'IN_SERVICE';
            return http.Response(
              jsonEncode({
                'serviceOrderId': 20,
                'orderNumber': 'SO-2026-0020',
                'status': 'IN_SERVICE',
                'estimatedCompletion': null,
              }),
              200,
            );
          }
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/service-orders/20/parts/401/issue') {
            partStatus = 'USED';
            return http.Response(
              jsonEncode({
                'partUsage': {
                  'partUsageId': 401,
                  'serviceOrderId': 20,
                  'partId': 5,
                  'partNumber': 'ROTOR-5',
                  'partName': 'Rear Brake Rotor',
                  'quantityRequested': 1,
                  'quantityUsed': 1,
                  'status': 'USED',
                  'currentStock': 1,
                },
              }),
              200,
            );
          }
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/service-orders/20/complete') {
            orderStatus = 'COMPLETED';
            return http.Response(
              jsonEncode({
                'serviceOrderId': 20,
                'orderNumber': 'SO-2026-0020',
                'status': 'COMPLETED',
                'estimatedCompletion': null,
              }),
              200,
            );
          }
          return http.Response(jsonEncode({'error': 'Unexpected'}), 500);
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: TechnicianOrderWorkScreen(
              serviceOrderId: 20,
              orderNumber: 'SO-2026-0020',
              session: _techSession,
              sessionGeneration: 1,
              repository: ServiceOrderRepository(
                client: client,
                baseUrl: 'http://127.0.0.1:3000',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // While WAITING_FOR_PARTS: checklist notes/advance & work log form are hidden/disabled, Resume & Cancel active
        expect(find.byKey(const Key('checklist_notes_301')), findsNothing);
        expect(find.byKey(const Key('add_work_log_button')), findsNothing);
        expect(find.byKey(const Key('tech_cancel_part_401')), findsOneWidget);
        expect(find.byKey(const Key('tech_resume_order_button')), findsOneWidget);

        // Resume -> IN_SERVICE
        await tester.ensureVisible(
          find.byKey(const Key('tech_resume_order_button')),
        );
        await tester.tap(find.byKey(const Key('tech_resume_order_button')));
        await tester.pumpAndSettle();
        expect(resumedCalled, isTrue);

        // Now IN_SERVICE: Issue Full Qty + Mark Unavailable available; Complete disabled until part issued
        expect(find.byKey(const Key('tech_issue_part_401')), findsOneWidget);
        expect(find.byKey(const Key('tech_pause_part_401')), findsOneWidget);
        final compBefore = tester.widget<FilledButton>(
          find.byKey(const Key('tech_complete_order_button')),
        );
        expect(compBefore.onPressed, isNull);

        await tester.ensureVisible(find.byKey(const Key('tech_issue_part_401')));
        await tester.tap(find.byKey(const Key('tech_issue_part_401')));
        await tester.pumpAndSettle();

        // Now part is USED and checklist is DONE -> Complete Service enabled!
        await tester.ensureVisible(
          find.byKey(const Key('tech_complete_order_button')),
        );
        await tester.tap(find.byKey(const Key('tech_complete_order_button')));
        await tester.pumpAndSettle();

        // Once COMPLETED: entire screen is strictly read-only!
        expect(find.byKey(const Key('tech_complete_order_button')), findsNothing);
        expect(find.byKey(const Key('tech_request_part_button')), findsNothing);
        expect(find.byKey(const Key('add_work_log_button')), findsNothing);
        expect(find.byKey(const Key('checklist_notes_301')), findsNothing);
      },
    );
  });

  group('Phase 3B AdvisorPartsScreen & Session Isolation', () {
    testWidgets(
      'restocks unavailable part, marks available, and discards stale in-flight response/error on session switch',
      (tester) async {
        var stock = 0;
        var status = 'UNAVAILABLE';
        final client = MockClient((request) async {
          if (request.method == 'GET' &&
              request.url.path == '/api/v1/service-orders/20/parts') {
            return http.Response(
              jsonEncode({
                'serviceOrderId': 20,
                'orderStatus': 'WAITING_FOR_PARTS',
                'parts': [
                  {
                    'partUsageId': 401,
                    'serviceOrderId': 20,
                    'partId': 5,
                    'partNumber': 'ROTOR-5',
                    'partName': 'Rear Brake Rotor',
                    'quantityRequested': 1,
                    'quantityUsed': 0,
                    'status': status,
                    'currentStock': stock,
                    'unitPriceCharged': '450.00',
                  },
                ],
              }),
              200,
            );
          }
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/advisor/parts/5/restock') {
            stock = 1;
            return http.Response(
              jsonEncode({
                'part': {
                  'partId': 5,
                  'partNumber': 'ROTOR-5',
                  'name': 'Rear Brake Rotor',
                  'unitPrice': '450.00',
                  'quantityInStock': 1,
                  'reorderLevel': 2,
                },
              }),
              200,
            );
          }
          if (request.method == 'PATCH' &&
              request.url.path ==
                  '/api/v1/service-orders/20/parts/401/mark-available') {
            status = 'AVAILABLE';
            return http.Response(
              jsonEncode({
                'partUsage': {
                  'partUsageId': 401,
                  'serviceOrderId': 20,
                  'partId': 5,
                  'partNumber': 'ROTOR-5',
                  'partName': 'Rear Brake Rotor',
                  'quantityRequested': 1,
                  'quantityUsed': 0,
                  'status': 'AVAILABLE',
                  'currentStock': 1,
                  'unitPriceCharged': '450.00',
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
            home: AdvisorPartsScreen(
              serviceOrderId: 20,
              orderNumber: 'SO-2026-0020',
              session: _advSession,
              sessionGeneration: 1,
              repository: ServiceOrderRepository(
                client: client,
                baseUrl: 'http://127.0.0.1:3000',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('advisor_restock_401')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('advisor_mark_avail_401')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('advisor_resume_order_button')),
          findsOneWidget,
        );

        // Verify stale in-flight error discard on session switch
        final completer = Completer<http.Response>();
        var activeGen = 2;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: AdvisorPartsScreen(
              key: const ValueKey('adv-parts-stale'),
              serviceOrderId: 20,
              orderNumber: 'SO-2026-0020',
              session: _advSession,
              sessionGeneration: 2,
              isSessionActive: (g, u) => g == activeGen && u == 1,
              repository: ServiceOrderRepository(
                client: MockClient((_) => completer.future),
                baseUrl: 'http://127.0.0.1:3000',
              ),
            ),
          ),
        );
        await tester.pump();
        activeGen = 3;
        completer.complete(
          http.Response(jsonEncode({'error': 'Stale parts boom'}), 500),
        );
        await tester.pump();
        expect(find.text('Stale parts boom'), findsNothing);
      },
    );
  });
}

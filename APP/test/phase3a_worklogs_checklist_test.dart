import 'dart:async';
import 'dart:convert';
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

Map<String, dynamic> _sampleWorkPayload({
  String item1Status = 'PLANNED',
  int? item1Labor,
  String? item1Notes,
}) {
  return {
    'order': {
      'serviceOrderId': 17,
      'orderNumber': 'SO-2026-0017',
      'status': 'IN_SERVICE',
      'plateNumber': 'MNO 7740',
      'vehicleName': '2023 Hyundai Tucson',
      'reportedProblem': 'Oil service and brake inspection',
      'estimatedCompletion': '2026-12-14T16:30:00.000Z',
      'canEditWork': true,
    },
    'items': [
      {
        'itemId': 101,
        'serviceName': 'Engine Oil & Filter Change',
        'quantity': '1.00',
        'workStatus': item1Status,
        'laborMinutes': item1Labor,
        'workNotes': item1Notes,
      },
      {
        'itemId': 102,
        'serviceName': 'Cancelled Scope Line',
        'quantity': '1.00',
        'workStatus': 'CANCELLED',
        'laborMinutes': null,
        'workNotes': null,
      },
    ],
    'workLogs': [],
  };
}

void main() {
  group('Phase 3A TechnicianOrderWorkScreen (FR-09)', () {
    testWidgets(
      'enforces forward-only PLANNED -> IN_PROGRESS -> DONE, keeps CANCELLED read-only, preserves status on notes/labor PATCH, adds work log, and renders zero prices',
      (tester) async {
        final patchBodies = <Map<String, dynamic>>[];
        var currentStatus = 'PLANNED';
        int? currentLabor;
        String? currentNotes;

        final client = MockClient((request) async {
          if (request.method == 'GET' &&
              request.url.path == '/api/v1/service-orders/17/parts') {
            return http.Response(
              jsonEncode({'serviceOrderId': 17, 'orderStatus': 'IN_SERVICE', 'parts': []}),
              200,
            );
          }
          if (request.method == 'GET' && request.url.path == '/api/v1/parts') {
            return http.Response(jsonEncode({'parts': []}), 200);
          }
          if (request.method == 'GET' &&
              request.url.path == '/api/v1/technician/orders/17/work') {
            return http.Response(
              jsonEncode(
                _sampleWorkPayload(
                  item1Status: currentStatus,
                  item1Labor: currentLabor,
                  item1Notes: currentNotes,
                ),
              ),
              200,
            );
          }
          if (request.method == 'PATCH' &&
              request.url.path == '/api/v1/technician/orders/17/items/101') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            patchBodies.add(body);
            if (body.containsKey('workStatus')) {
              currentStatus = body['workStatus'] as String;
            }
            if (body.containsKey('laborMinutes')) {
              currentLabor = body['laborMinutes'] as int?;
            }
            if (body.containsKey('workNotes')) {
              currentNotes = body['workNotes'] as String?;
            }
            return http.Response(
              jsonEncode({
                'item': {
                  'itemId': 101,
                  'serviceName': 'Engine Oil & Filter Change',
                  'quantity': '1.00',
                  'workStatus': currentStatus,
                  'laborMinutes': currentLabor,
                  'workNotes': currentNotes,
                },
              }),
              200,
            );
          }
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/technician/orders/17/work-logs') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'workLog': {
                  'workLogId': 501,
                  'activityDescription': body['activityDescription'],
                  'diagnosticResult': body['diagnosticResult'],
                  'createdAt': '2026-12-12T17:30:00.000Z',
                  'technicianName': 'Omar Technician',
                },
              }),
              201,
            );
          }
          return http.Response(jsonEncode({'error': 'Unexpected'}), 500);
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: TechnicianOrderWorkScreen(
              serviceOrderId: 17,
              orderNumber: 'SO-2026-0017',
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

        // Zero pricing text rendered
        expect(find.textContaining('EGP'), findsNothing);

        // CANCELLED item (102) has NO advance or notes buttons
        expect(find.byKey(const Key('checklist_advance_102')), findsNothing);
        expect(find.byKey(const Key('checklist_notes_102')), findsNothing);

        // Notes/labor-only PATCH preserves PLANNED status (omits workStatus)
        await tester.tap(find.byKey(const Key('checklist_notes_101')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('item_labor_minutes_field')),
          '30',
        );
        await tester.enterText(
          find.byKey(const Key('item_work_notes_field')),
          'Replaced drain gasket',
        );
        await tester.tap(find.byKey(const Key('save_item_notes_button')));
        await tester.pumpAndSettle();

        expect(patchBodies.last.containsKey('workStatus'), isFalse);
        expect(patchBodies.last['laborMinutes'], 30);
        expect(find.text('Planned'), findsOneWidget);

        // Forward step 1: PLANNED -> IN_PROGRESS ("Start Item")
        expect(find.text('Start Item'), findsOneWidget);
        await tester.tap(find.byKey(const Key('checklist_advance_101')));
        await tester.pumpAndSettle();
        expect(patchBodies.last['workStatus'], 'IN_PROGRESS');
        expect(find.text('In Progress'), findsOneWidget);

        // Forward step 2: IN_PROGRESS -> DONE ("Mark Done")
        expect(find.text('Mark Done'), findsOneWidget);
        await tester.tap(find.byKey(const Key('checklist_advance_101')));
        await tester.pumpAndSettle();
        expect(patchBodies.last['workStatus'], 'DONE');
        expect(find.text('Done'), findsOneWidget);

        // Once DONE, advance/backward status button disappears completely
        expect(find.byKey(const Key('checklist_advance_101')), findsNothing);

        // Add order-level work log
        await tester.ensureVisible(
          find.byKey(const Key('work_log_activity_field')),
        );
        await tester.enterText(
          find.byKey(const Key('work_log_activity_field')),
          'Completed synthetic oil change and road test.',
        );
        await tester.enterText(
          find.byKey(const Key('work_log_diagnostic_field')),
          'Engine idle normal, zero leaks.',
        );
        await tester.ensureVisible(find.byKey(const Key('add_work_log_button')));
        await tester.tap(find.byKey(const Key('add_work_log_button')));
        await tester.pumpAndSettle();

        expect(
          find.text('Completed synthetic oil change and road test.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'scrolls cleanly at 320x568 with 1.6x text scale and supports RTL without overflow',
      (tester) async {
        final client = MockClient((request) async {
          if (request.url.path == '/api/v1/service-orders/17/parts') {
            return http.Response(
              jsonEncode({'serviceOrderId': 17, 'orderStatus': 'IN_SERVICE', 'parts': []}),
              200,
            );
          }
          if (request.url.path == '/api/v1/parts') {
            return http.Response(jsonEncode({'parts': []}), 200);
          }
          return http.Response(jsonEncode(_sampleWorkPayload()), 200);
        });

        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 568),
                textScaler: TextScaler.linear(1.6),
              ),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: TechnicianOrderWorkScreen(
                  serviceOrderId: 17,
                  orderNumber: 'SO-2026-0017',
                  session: _techSession,
                  sessionGeneration: 1,
                  repository: ServiceOrderRepository(
                    client: client,
                    baseUrl: 'http://127.0.0.1:3000',
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        await tester.drag(
          find.byKey(const Key('tech_work_scroll_view')),
          const Offset(0, -300),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'discards stale in-flight data AND stale error on TechnicianOrderWorkScreen after session switch',
      (tester) async {
        final dataCompleter = Completer<http.Response>();
        var activeGen = 1;
        var activeUid = 2;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: TechnicianOrderWorkScreen(
              serviceOrderId: 17,
              orderNumber: 'SO-2026-0017',
              session: _techSession,
              sessionGeneration: 1,
              isSessionActive: (g, u) => g == activeGen && u == activeUid,
              repository: ServiceOrderRepository(
                client: MockClient((_) => dataCompleter.future),
                baseUrl: 'http://127.0.0.1:3000',
              ),
            ),
          ),
        );
        await tester.pump();

        activeGen = 2;
        activeUid = 99;
        dataCompleter.complete(
          http.Response(jsonEncode(_sampleWorkPayload()), 200),
        );
        await tester.pump();
        expect(find.text('Engine Oil & Filter Change'), findsNothing);

        final errCompleter = Completer<http.Response>();
        var activeGen2 = 3;
        var activeUid2 = 2;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: TechnicianOrderWorkScreen(
              key: const ValueKey('work-err-race'),
              serviceOrderId: 17,
              orderNumber: 'SO-2026-0017',
              session: _techSession,
              sessionGeneration: 3,
              isSessionActive: (g, u) => g == activeGen2 && u == activeUid2,
              repository: ServiceOrderRepository(
                client: MockClient((_) => errCompleter.future),
                baseUrl: 'http://127.0.0.1:3000',
              ),
            ),
          ),
        );
        await tester.pump();

        activeGen2 = 4;
        activeUid2 = 99;
        errCompleter.complete(
          http.Response(jsonEncode({'error': 'Stale work boom'}), 500),
        );
        await tester.pump();
        expect(find.text('Stale work boom'), findsNothing);
      },
    );
  });
}

import 'dart:async';
import 'dart:convert';

import 'package:car_maintenance_app/src/app/advisor_intake_screen.dart';
import 'package:car_maintenance_app/src/storage/auth_repository.dart';
import 'package:car_maintenance_app/src/storage/service_order_repository.dart';
import 'package:car_maintenance_app/src/styles/app_theme.dart';
import 'package:car_maintenance_app/src/utils/app_enums.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Finder key(String name) => find.byKey(Key(name));
Future<void> tap(WidgetTester tester, String name) async {
  final control = key(name);
  await tester.ensureVisible(control);
  await tester.pumpAndSettle();
  await tester.tap(control);
  await tester.pumpAndSettle();
}

class Harness {
  final List<String> statuses;
  Harness([this.statuses = const []]);
  String state = 'BOOKED';
  int? linked;
  int loads = 0;
  int visits = 0;
  bool active = true;
  final requests = <http.Request>[];
  final response = Completer<http.Response>();
  http.Response json(Object data, [int code = 200]) =>
      http.Response(jsonEncode(data), code);
  late final repo = ServiceOrderRepository(
    baseUrl: 'http://localhost',
    client: MockClient((r) async {
      final path = r.url.path;
      if (r.method == 'POST') {
        requests.add(r);
        return response.future;
      }
      if (path.endsWith('/intake-options')) return json({'customers': []});
      if (path.endsWith('/orders')) {
        loads++;
        return json({
          'orders': [
            for (var i = 0; i < statuses.length; i++)
              {
                'serviceOrderId': 31 + i,
                'orderNumber': 'SO-31$i',
                'customerName': 'Owner',
                'vehicleName': '2022 Honda City',
                'plateNumber': 'NEW 31',
                'status': statuses[i],
                'odometerInKm': 5600,
                'reportedProblem': 'Cold start',
                'estimateApproved': true,
                'finalCost': '120.00',
              },
          ],
        });
      }
      if (path.endsWith('/appointments')) {
        visits++;
        return json({
          'appointments': [
            {
              'appointmentId': 41,
              'customerName': 'New Owner',
              'vehicleName': 'Honda City',
              'plateNumber': 'NEW 31',
              'requestedDatetime': '2026-12-12T22:15:00Z',
              'problemDescription': 'Cold start',
              'requestedServices': [
                {'name': 'Oil change'},
              ],
              'currentOdometerKm': 5600,
              'status': state,
              'convertedServiceOrderId': linked,
            },
          ],
        });
      }
      if (path.endsWith('/invoice')) {
        return json({'error': 'No invoice', 'code': 'INVOICE_NOT_FOUND'}, 404);
      }
      return json({}, 404);
    }),
  );

  Future<void> open(WidgetTester t, {bool small = false, int gen = 1}) async {
    if (small) {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
    }
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => Directionality(
          textDirection: small ? TextDirection.rtl : TextDirection.ltr,
          child: MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(small ? 1.6 : 1)),
            child: child!,
          ),
        ),
        home: AdvisorIntakeScreen(
          session: const AuthSession(
            token: 'mock',
            userId: 17,
            username: 'qa',
            role: UserRole.serviceAdvisor,
            fullName: 'Advisor',
          ),
          sessionGeneration: gen,
          isSessionActive: (g, u) => active && g == gen && u == 17,
          repository: repo,
          onSignOut: () {},
          nowUtcProvider: () => DateTime.utc(2026, 12, 12, 10),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> checkIn(WidgetTester t) async {
    await tap(t, 'advisor_appointments');
    await tap(t, 'checkin_41');
    await tap(t, 'advisor_confirm');
  }
}

void main() {
  testWidgets(
    '320x568 RTL 1.6x shows center time, details and validates check-in once',
    (t) async {
      final h = Harness([]);
      await h.open(t, small: true);
      await tap(t, 'advisor_appointments');
      for (final label in [
        'New Owner',
        'Honda City',
        'NEW 31',
        'Dec 13, 12:15 AM',
        'Oil change',
        'Cold start',
      ]) {
        expect(find.textContaining(label), findsWidgets);
      }
      await tap(t, 'checkin_41');
      await t.enterText(key('advisor_action_input'), '5599');
      await tap(t, 'advisor_confirm');
      expect(h.requests, isEmpty);
      expect(find.textContaining('Enter at least'), findsOneWidget);
      await t.enterText(key('advisor_action_input'), '5610');
      await tap(t, 'advisor_confirm');
      expect(t.widget<FilledButton>(key('checkin_41')).onPressed, isNull);
      expect(h.requests.single.url.path, '/api/v1/appointments/41/checkin');
      expect(jsonDecode(h.requests.single.body), {'odometerInKm': 5610});
      h.state = 'ARRIVED';
      h.linked = 31;
      h.statuses.add('PENDING');
      h.response.complete(
        h.json({'orderNumber': 'SO-310', 'status': 'PENDING'}, 201),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('Created SO-310'), findsOneWidget);
      expect(key('checkin_41'), findsNothing);
      expect(key('cancel_order_31'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  for (final state in ['ARRIVED', 'CANCELLED']) {
    testWidgets(
      '409 reloads $state appointment and linked order when present',
      (t) async {
        final h = Harness([]);
        await h.open(t);
        await h.checkIn(t);
        h.state = state;
        if (state == 'ARRIVED') {
          h.linked = 31;
          h.statuses.add('PENDING');
        }
        h.response.complete(
          h.json({
            'code': 'APPOINTMENT_ALREADY_CONVERTED',
            'error': 'Booking changed',
          }, 409),
        );
        await t.pumpAndSettle();
        expect(h.requests, hasLength(1));
        expect(h.visits, 2);
        expect(h.loads, 2);
        expect(key('checkin_41'), findsNothing);
        expect(find.textContaining('Booking changed'), findsOneWidget);
        expect(
          find.textContaining('Existing order: SO-310'),
          state == 'ARRIVED' ? findsOneWidget : findsNothing,
        );
      },
    );
  }
  for (final status in ['PENDING', 'IN_SERVICE', 'WAITING_FOR_PARTS']) {
    testWidgets(
      '320x568 RTL 1.6x $status cancellation requires reason and correct decision',
      (t) async {
        final h = Harness([status]);
        await h.open(t, small: true);
        await tap(t, 'cancel_order_31');
        if (status != 'PENDING') {
          expect(
            t.widget<FilledButton>(key('advisor_confirm')).onPressed,
            isNull,
          );
          await tap(t, 'advisor_consent');
        } else {
          expect(key('advisor_consent'), findsNothing);
        }
        await t.enterText(key('advisor_action_input'), '   ');
        await tap(t, 'advisor_confirm');
        expect(h.requests, isEmpty);
        await t.enterText(key('advisor_action_input'), '  Owner request ');
        await tap(t, 'advisor_confirm');
        expect(t.widget<TextButton>(key('cancel_order_31')).onPressed, isNull);
        expect(h.requests.single.url.path, '/api/v1/service-orders/31/cancel');
        expect(jsonDecode(h.requests.single.body), {
          'reason': 'Owner request',
          'customerApprovedCancellation': status == 'IN_SERVICE',
          'customerRefusedDelay': status == 'WAITING_FOR_PARTS',
        });
        h.statuses[0] = 'CANCELLED';
        h.response.complete(
          h.json({'status': 'CANCELLED', 'preservedUsedParts': 1}),
        );
        await t.pumpAndSettle();
        expect(key('cancel_order_31'), findsNothing);
        expect(find.textContaining('Used parts were retained'), findsWidgets);
        expect(t.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'conflict reloads terminal states and keeps completed invoice workflow accessible',
    (t) async {
      final h = Harness(['PENDING', 'DELIVERED', 'CANCELLED']);
      await h.open(t);
      await tap(t, 'cancel_order_31');
      await t.enterText(key('advisor_action_input'), 'Reason');
      await tap(t, 'advisor_confirm');
      h.statuses[0] = 'COMPLETED';
      h.response.complete(
        h.json({
          'code': 'INVALID_CANCELLATION_STATUS',
          'error': 'Already completed',
        }, 409),
      );
      await t.pumpAndSettle();
      expect(h.loads, 2);
      expect(find.text('Cancel Order'), findsNothing);
      expect(find.textContaining('Already completed'), findsWidgets);
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      await tap(t, 'advisor_invoice_handover_31');
      expect(key('generate_invoice_button'), findsOneWidget);
    },
  );

  for (final error in [false, true]) {
    testWidgets(
      'discard stale ${error ? "error" : "success"} after session change',
      (t) async {
        final h = Harness(['PENDING']);
        await h.open(t);
        if (error) {
          await tap(t, 'cancel_order_31');
          await t.enterText(key('advisor_action_input'), 'Reason');
          await tap(t, 'advisor_confirm');
          h.active = false;
        } else {
          await h.checkIn(t);
          await h.open(t, gen: 2);
        }
        final before = h.loads;
        h.response.complete(
          error
              ? h.json({'error': 'stale failure'}, 409)
              : h.json({'orderNumber': 'stale success'}, 201),
        );
        await t.pumpAndSettle();
        expect(h.loads, before);
        expect(find.textContaining('stale'), findsNothing);
        expect(t.takeException(), isNull);
      },
    );
  }
}

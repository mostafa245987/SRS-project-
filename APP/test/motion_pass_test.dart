import 'dart:async';

import 'package:car_maintenance_app/src/storage/api_config.dart';

import 'dart:convert';

import 'package:car_maintenance_app/src/app/advisor_parts_screen.dart';
import 'package:car_maintenance_app/src/app/technician_order_work_screen.dart';
import 'package:car_maintenance_app/src/app/customer_home_screen.dart';
import 'package:car_maintenance_app/src/components/session_feedback.dart';
import 'package:car_maintenance_app/src/storage/auth_repository.dart';
import 'package:car_maintenance_app/src/storage/service_order_repository.dart';
import 'package:car_maintenance_app/src/styles/app_theme.dart';
import 'package:car_maintenance_app/src/utils/app_enums.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

AuthSession session(UserRole role, [int id = 1]) => AuthSession(
  token: 'mock-$id',
  userId: id,
  username: 'test',
  role: role,
  fullName: 'Test User',
);
Finder keyed(String key) => find.byKey(Key(key));
http.Response ok(Object data, [int code = 200]) =>
    http.Response(jsonEncode(data), code);
Widget host(Widget child, bool compact) => MaterialApp(
  theme: AppTheme.lightTheme,
  home: child,
  builder: (context, body) => compact
      ? Directionality(
          textDirection: TextDirection.rtl,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(1.6),
              disableAnimations: true,
            ),
            child: body!,
          ),
        )
      : body!,
);
Future<void> press(WidgetController t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> staff(
  WidgetController t,
  Future<void> Function(Widget) mount,
  bool tech,
  bool compact,
) async {
  final write = Completer<void>();
  final read = Completer<http.Response>();
  int reads = 0, writes = 0;
  final repo = ServiceOrderRepository(
    baseUrl: 'http://localhost',
    client: MockClient((req) async {
      final path = req.url.path;
      if (req.method == 'POST') {
        writes++;
        await write.future;
        return ok({
          'part': {
            'partId': 5,
            'partNumber': 'A',
            'name': 'Rotor',
            'unitPrice': '10',
            'quantityInStock': 2,
            'reorderLevel': 1,
          },
        });
      }
      if (path.endsWith('/work')) {
        return ok({
          'order': {
            'serviceOrderId': 20,
            'orderNumber': 'SO20',
            'status': 'WAITING_FOR_PARTS',
            'plateNumber': 'ABC',
            'vehicleName': 'Kia Rio',
            'reportedProblem': 'Check brakes',
            'canEditWork': false,
          },
          'items': [],
          'workLogs': [],
        });
      }
      if (path == '/api/v1/parts') return ok({'parts': []});
      if (++reads == 2) return read.future;
      return ok({
        'serviceOrderId': 20,
        'orderStatus': 'WAITING_FOR_PARTS',
        'parts': List.generate(
          8,
          (i) => {
            'partUsageId': 401 + i,
            'serviceOrderId': 20,
            'partId': 5,
            'partNumber': 'A',
            'partName': 'Rotor $i',
            'quantityRequested': 1,
            'quantityUsed': 0,
            'status': 'UNAVAILABLE',
            'currentStock': 1,
            'unitPriceCharged': '10',
          },
        ),
      });
    }),
  );
  await mount(
    host(
      tech
          ? TechnicianOrderWorkScreen(
              serviceOrderId: 20,
              orderNumber: 'SO20',
              session: session(UserRole.technician),
              sessionGeneration: 1,
              repository: repo,
            )
          : AdvisorPartsScreen(
              serviceOrderId: 20,
              orderNumber: 'SO20',
              session: session(UserRole.serviceAdvisor),
              sessionGeneration: 1,
              repository: repo,
            ),
      compact,
    ),
  );
  await t.pumpAndSettle();
  ScrollPosition position() =>
      t.state<ScrollableState>(find.byType(Scrollable).first).position;
  final scroll = position();
  scroll.jumpTo(180);
  await t.pumpAndSettle();
  final refresh = keyed(
    tech ? 'tech_work_refresh_button' : 'advisor_parts_refresh',
  );
  var offset = scroll.pixels;
  if (!tech) {
    await press(t, keyed('advisor_restock_404'));
    offset = scroll.pixels;
    expect(t.widget<IconButton>(refresh).onPressed, isNull);
    expect(
      t.widget<ButtonStyleButton>(keyed('advisor_mark_avail_404')).onPressed,
      isNull,
    );
    write.complete();
    await t.pumpAndSettle();
  } else {
    await press(t, refresh);
  }
  expect(position().pixels, offset);
  expect(offset, greaterThan(0));
  expect(reads, 2);
  expect(position(), same(scroll));
  expect(find.byType(CircularProgressIndicator), findsNothing);
  if (compact) {
    expect(
      t.widget<AnimatedOpacity>(find.byType(AnimatedOpacity).first).duration,
      Duration.zero,
    );
  }
  read.complete(ok({'error': 'Read unavailable'}, 503));
  await t.pumpAndSettle();
  expect(keyed('retry_refresh'), findsOneWidget);
  expect(position().pixels, offset);
  if (!tech) expect(find.textContaining('Restocked Rotor'), findsOneWidget);
  await press(t, keyed('retry_refresh'));
  expect(position().pixels, offset);
  expect(reads, 3);
  expect(writes, tech ? 0 : 1);
  expect(keyed('retry_refresh'), findsNothing);
}

Future<void> customer(
  WidgetController t,
  Future<void> Function(Widget) mount,
  bool compact,
) async {
  int homes = 0, appointments = 0;
  Map<String, dynamic>? booked;
  final historyRequests = <String>[];
  Map<String, dynamic> vehicle(int id) => {
    'vehicleId': id,
    'plateNumber': 'ABC$id',
    'make': 'Kia',
    'model': 'Rio',
    'modelYear': 2023,
    'currentOdometerKm': 12500,
    'orderCount': 0,
  };
  final repo = ServiceOrderRepository(
    baseUrl: 'http://localhost',
    client: MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('/home')) {
        homes++;
        return ok({
          'vehicle': vehicle(80),
          'activeOrder': null,
          'upcomingAppointment': null,
        });
      }
      if (path.endsWith('/history')) {
        historyRequests.add(path);
        return ok({'vehicle': vehicle(81), 'currency': 'EGP', 'history': []});
      }
      if (path.endsWith('/vehicles')) {
        return ok({
          'vehicles': [vehicle(80), vehicle(81)],
        });
      }
      if (path.endsWith('/service-types')) {
        return ok({
          'serviceTypes': [
            {'serviceTypeId': 1, 'name': 'Oil', 'standardPrice': '450.00'},
          ],
        });
      }
      if (req.method == 'POST') {
        booked = jsonDecode(req.body);
        return ok({
          'appointment': {'appointmentNumber': 'APT-1'},
        }, 201);
      }
      appointments++;
      return ok({'appointments': []});
    }),
  );
  Future<void> account(int id) async {
    await mount(
      host(
        CustomerHomeScreen(
          mode: AppMode.live,
          session: session(UserRole.customer, id),
          sessionGeneration: id,
          repository: repo,
        ),
        compact,
      ),
    );
    await t.pumpAndSettle();
    await press(t, find.text('Services'));
  }

  await account(1);
  if (compact) {
    expect(
      t.widget<NavigationBar>(find.byType(NavigationBar)).animationDuration,
      Duration.zero,
    );
  }
  final field = keyed('booking_problem_field');
  final dropdown = keyed('booking_vehicle_dropdown');
  final chip = keyed('booking_service_chip_1');
  await press(t, dropdown);
  await press(t, find.textContaining('ABC81').last);
  await press(t, chip);
  TextEditingController draft() => t.widget<TextField>(field).controller!;
  draft().text = 'Keep this draft';
  await press(t, find.text('Vehicles'));
  await press(t, keyed('vehicle_view_history_81'));
  await press(t, find.text('Home'));
  await press(t, find.text('History'));
  expect(historyRequests, ['/api/v1/vehicles/81/history']);
  await press(t, keyed('live_refresh_button'));
  expect(historyRequests.length, 2);
  expect(historyRequests.last, '/api/v1/vehicles/81/history');
  await press(t, find.text('Services'));
  expect(appointments, 1);
  await press(t, keyed('live_refresh_button'));
  expect(appointments, 2);
  expect(draft().text, 'Keep this draft');
  expect(t.state<FormFieldState<int>>(dropdown).value, 81);
  await press(t, keyed('booking_submit_button'));
  expect(booked?['vehicleId'], 81);
  expect(booked?['problemDescription'], 'Keep this draft');
  expect(homes, 2);
  expect(appointments, 3);
  expect(keyed('customer_booking_banner'), findsOneWidget);
  draft().text = 'Private draft';
  await account(2);
  expect(draft().text, isEmpty);
  expect(t.state<FormFieldState<int>>(dropdown).value, 80);
  expect(keyed('customer_booking_banner'), findsNothing);
}

void main() {
  for (final compact in [true, false]) {
    for (final role in ['advisor', 'technician', 'customer']) {
      testWidgets(
        '$role refresh and session state (compact RTL reduced motion: $compact)',
        (t) async {
          if (compact) {
            t.view.physicalSize = const Size(320, 568);
            t.view.devicePixelRatio = 1;
            addTearDown(t.view.resetPhysicalSize);
            addTearDown(t.view.resetDevicePixelRatio);
          }
          if (role == 'customer') {
            await customer(t, t.pumpWidget, compact);
          } else {
            await staff(t, t.pumpWidget, role == 'technician', compact);
          }
        },
      );
    }
  }
  testWidgets('coalesce successes, preserve error action and clear session', (
    t,
  ) async {
    final feedback = SessionFeedback();
    Widget app(SessionFeedback f) => host(
      ScaffoldMessenger(
        key: f.key,
        child: const Scaffold(body: SizedBox()),
      ),
      true,
    );
    await t.pumpWidget(app(feedback));
    void success(String s) => feedback.success(SnackBar(content: Text(s)));
    success('old');
    await t.pumpAndSettle();
    success('new');
    await t.pumpAndSettle();
    expect(find.text('new'), findsOneWidget);
    var tried = false;
    feedback.error(
      SnackBar(
        content: const Text('failed'),
        action: SnackBarAction(label: 'Retry', onPressed: () => tried = true),
      ),
    );
    await t.pumpAndSettle();
    success('first');
    success('latest');
    await t.pumpAndSettle();
    await t.tap(find.text('Retry'));
    await t.pumpAndSettle();
    expect(tried, isTrue);
    expect(find.text('latest'), findsOneWidget);
    await t.pumpWidget(app(SessionFeedback()));
    await t.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });
}

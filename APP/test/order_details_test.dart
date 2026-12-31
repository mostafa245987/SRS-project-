import 'dart:async';

import 'package:drivecare/app_state.dart';
import 'package:drivecare/screens/dashboard_screen.dart';
import 'package:drivecare/screens/maintenance_screen.dart';
import 'package:drivecare/screens/order_details_screen.dart';
import 'package:drivecare/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support/fake_backend.dart';

Widget harness(AppState state, Widget home) => AppScope(
  state: state,
  child: MaterialApp(theme: AppTheme.dark, home: home),
);

void main() {
  testWidgets('an active order on the Dashboard opens Order Details', (
    tester,
  ) async {
    final state = AppState()..enterDemoMode();
    await tester.pumpWidget(
      harness(
        state,
        Scaffold(
          backgroundColor: AppTheme.dark.scaffoldBackgroundColor,
          body: DashboardScreen(onOpenTab: (_) {}),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.textContaining('Active service'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(OrderDetailsScreen), findsOneWidget);
    expect(find.text('SO-2026-0142'), findsWidgets);
    expect(find.text('Technician is servicing the front brakes.'), findsWidgets);
  });

  testWidgets('an active order on Maintenance opens Order Details', (
    tester,
  ) async {
    final state = AppState()..enterDemoMode();
    await tester.pumpWidget(
      harness(
        state,
        Scaffold(
          backgroundColor: AppTheme.dark.scaffoldBackgroundColor,
          body: const MaintenanceScreen(),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.textContaining('SO-2026-0142'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(OrderDetailsScreen), findsOneWidget);
    expect(find.text('Demo preview'), findsNothing);
    expect(find.text('2022 Toyota Corolla'), findsOneWidget);
  });

  testWidgets('only customer-safe fields are rendered', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final backend = FakeBackend();
    final state = await backend.signIn();
    await tester.pumpWidget(
      harness(state, const OrderDetailsScreen(orderId: 142)),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('SO-2026-0142'), findsOneWidget);
    expect(find.text('Front brakes being serviced.'), findsOneWidget);
    expect(find.text('Squeal from the front when braking.'), findsOneWidget);
    expect(find.text('ABC 8291 · 48250 km'), findsOneWidget);

    expect(find.textContaining('SECRET'), findsNothing);
    expect(find.textContaining('WORK LOG'), findsNothing);
    expect(find.textContaining('FINDINGS'), findsNothing);
  });

  testWidgets('estimate approval is offered only while undecided', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final backend = FakeBackend()
      ..orderDetails = emptyOrderDetails(
        status: 'PENDING',
        estimate: {
          'versionNumber': 1,
          'versionHash': 'hash',
          'currency': 'EGP',
          'total': '1,200.00',
          'servicesSubtotal': '1,200.00',
          'partsSubtotal': '0.00',
          'customerNotes': null,
          'currentDecision': null,
          'items': [
            {
              'description': 'Brake service',
              'quantity': '1',
              'unitPrice': '1,200.00',
              'lineTotal': '1,200.00',
              'lineType': 'SERVICE',
            },
          ],
        },
      );
    final state = await backend.signIn();
    await tester.pumpWidget(
      harness(state, const OrderDetailsScreen(orderId: 142)),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('order_approve')), findsOneWidget);
    expect(find.byKey(const Key('order_decline')), findsOneWidget);
    expect(find.byKey(const Key('order_cancel')), findsNothing);

    await tester.tap(find.byKey(const Key('order_approve')));
    await tester.pump();
    await tester.pump();

    expect(backend.countOf('POST', '/api/v1/service-orders/142/estimate/decision'), 1);
  });

  testWidgets('a decided estimate hides the approve and decline buttons', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final backend = FakeBackend()
      ..orderDetails = emptyOrderDetails(
        status: 'PENDING',
        estimate: {
          'versionNumber': 1,
          'versionHash': 'hash',
          'currency': 'EGP',
          'total': '100.00',
          'servicesSubtotal': '100.00',
          'partsSubtotal': '0.00',
          'currentDecision': {'decision': 'APPROVED'},
          'items': [],
        },
      );
    final state = await backend.signIn();
    await tester.pumpWidget(
      harness(state, const OrderDetailsScreen(orderId: 142)),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('order_approve')), findsNothing);
    expect(find.byKey(const Key('order_decline')), findsNothing);
  });

  testWidgets('customer accounts never see the cancel action', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final backend = FakeBackend();
    final state = await backend.signIn();
    expect(state.role.dbValue, 'CUSTOMER');
    await tester.pumpWidget(
      harness(state, const OrderDetailsScreen(orderId: 142)),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('order_cancel')), findsNothing);
  });

  testWidgets('a session change discards a late order response', (
    tester,
  ) async {
    final backend = FakeBackend();
    final completer = Completer<http.Response>();
    backend.orderDetailsResponder = () => completer.future;
    final state = await backend.signIn();
    await tester.pumpWidget(
      harness(state, const OrderDetailsScreen(orderId: 142)),
    );
    await tester.pump();

    state.signOut();
    await tester.pump();

    completer.complete(jsonResponse(emptyOrderDetails()));
    await tester.pump();
    await tester.pump();

    expect(find.text('Front brakes being serviced.'), findsNothing);
    expect(find.text('SO-2026-0142'), findsNothing);
  });
}

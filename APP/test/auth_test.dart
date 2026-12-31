import 'package:drivecare/api/models.dart';
import 'package:drivecare/app_state.dart';
import 'package:drivecare/screens/login_screen.dart';
import 'package:drivecare/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_backend.dart';

void main() {
  test('unreachable server fails closed and never opens Demo Mode', () async {
    final backend = FakeBackend()..offline = true;
    final state = AppState(api: backend.api());

    final error = await state.signInWithCredentials(
      username: 'owner',
      password: 'secret12',
    );

    expect(error, isNotNull);
    expect(state.isAuthenticated, isFalse);
    expect(state.isDemo, isFalse);
    expect(state.isLive, isFalse);
    expect(state.vehicle, isNull);
    expect(state.session, isNull);
  });

  test('a 503 sign-in fails closed on the login screen', () async {
    final backend = FakeBackend()..loginStatus = 503;
    final state = AppState(api: backend.api());

    final error = await state.signInWithCredentials(
      username: 'owner',
      password: 'secret12',
    );

    expect(error, isNotNull);
    expect(state.isAuthenticated, isFalse);
    expect(state.isDemo, isFalse);
  });

  test('explicit Demo Mode makes zero network calls', () async {
    final backend = FakeBackend();
    final state = AppState(api: backend.api());

    state.enterDemoMode();

    expect(state.isDemo, isTrue);
    expect(state.isAuthenticated, isTrue);
    expect(state.vehicle, isNotNull);

    await state.refreshAll();
    await state.bookService(
      vehicleId: 1,
      when: DateTime.utc(2026, 12, 20, 10),
      description: 'Brake noise',
      serviceTypeIds: [1],
    );
    await state.askAutoCare(message: 'brake squeal', history: const []);
    await state.loadOrderDetails(142);

    expect(backend.count, 0, reason: backend.calls.join(', '));
  });

  test('sign-out and Demo switch move the session generation', () async {
    final backend = FakeBackend();
    final state = AppState(api: backend.api());
    final start = state.sessionGeneration;

    await state.signInWithCredentials(
      username: 'owner',
      password: 'secret12',
    );
    final afterLogin = state.sessionGeneration;
    expect(afterLogin, greaterThan(start));
    expect(state.role, UserRole.customer);

    state.signOut();
    expect(state.sessionGeneration, greaterThan(afterLogin));
    expect(state.isAuthenticated, isFalse);

    state.enterDemoMode();
    expect(state.sessionGeneration, greaterThan(afterLogin + 1));
    expect(state.isDemo, isTrue);
  });

  test('the parsed role is preserved for staff accounts', () async {
    final backend = FakeBackend()..role = 'TECHNICIAN';
    final state = AppState(api: backend.api());

    await state.signInWithCredentials(
      username: 'tech',
      password: 'secret12',
    );

    expect(state.role, UserRole.technician);
    expect(state.session?.role, UserRole.technician);
  });

  testWidgets('Continue in Offline Demo enters Demo Mode with no requests', (
    tester,
  ) async {
    final backend = FakeBackend();
    final state = AppState(api: backend.api());

    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const LoginScreen(),
          routes: {'/home': (_) => const SizedBox.shrink()},
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Continue in Offline Demo'));
    await tester.pumpAndSettle();
    expect(find.text('Offline Demo roles'), findsOneWidget);
    await tester.tap(find.text('Customer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(state.isDemo, isTrue);
    expect(state.isAuthenticated, isTrue);
    expect(backend.count, 0);
    expect(find.text('Demo'), findsNothing); // login screen was left
  });
}

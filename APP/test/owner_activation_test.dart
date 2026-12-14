import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:car_maintenance_app/src/app/owner_activation_screen.dart';
import 'package:car_maintenance_app/src/app/login_screen.dart';
import 'package:car_maintenance_app/src/storage/auth_repository.dart';
import 'package:car_maintenance_app/src/storage/service_order_repository.dart';

const fixtureCode = 'mock-only-activation-value';
const fixtureOwner = AdvisorCustomerOption(
  customerId: 900,
  fullName: 'Mock owner',
  vehicles: [],
);

Future<void> fillCode(WidgetTester tester, {String? confirmation}) async {
  final inputs = {
    'code': fixtureCode,
    'username': 'mock_owner',
    'password': 'mock-only-password',
    'confirm': confirmation ?? 'mock-only-password',
  };
  for (final entry in inputs.entries) {
    final finder = find.byKey(ValueKey('activation_${entry.key}'));
    await tester.ensureVisible(finder);
    await tester.enterText(finder, entry.value);
  }
  await tester.ensureVisible(find.byKey(const Key('activation_submit')));
  await tester.tap(find.byKey(const Key('activation_submit')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Owner validates confirmation, handles rejected code, and returns to login',
    (tester) async {
      var calls = 0;
      final repo = ServiceOrderRepository(
        client: MockClient((request) async {
          calls++;
          expect(request.url.path, '/api/v1/auth/activate-customer');
          expect(request.headers.containsKey('Authorization'), false);
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['token'] == fixtureCode, true);
          expect(body['username'], 'mock_owner');
          expect(body.containsKey('confirm'), false);
          return calls == 1
              ? http.Response('{"code":"INVALID_ACTIVATION_TOKEN"}', 400)
              : http.Response('{"activated":true}', 201);
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: LoginScreen(
            authRepository: AuthRepository(),
            activationRepository: repo,
            onSignedIn: (_) =>
                fail('Activation must not sign in automatically'),
            onOpenDemoMode: () {},
          ),
        ),
      );
      final opener = find.byKey(const Key('open_owner_activation'));
      await tester.ensureVisible(opener);
      await tester.tap(opener);
      await tester.pumpAndSettle();
      await fillCode(tester, confirmation: 'mock-only-mismatch');
      expect(find.text('Passwords must match.'), findsOneWidget);
      expect(calls, 0);
      await fillCode(tester);
      expect(
        find.textContaining('invalid, expired, or already used'),
        findsOneWidget,
      );
      await fillCode(tester);
      expect(calls, 2);
      final user = tester.widget<TextField>(
        find.byKey(const Key('login_username_field')),
      );
      final pass = tester.widget<TextField>(
        find.byKey(const Key('login_password_field')),
      );
      expect(user.controller!.text, 'mock_owner');
      expect(pass.controller!.text.isEmpty, true);
    },
  );

  for (final scale in [1.0, 1.6]) {
    testWidgets('Activation forms fit 320x568 RTL at $scale', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = ServiceOrderRepository(
        client: MockClient(
          (_) async => http.Response(
            '{"activationToken":"$fixtureCode","expiresAt":"2030-12-20T15:00:00Z"}',
            201,
          ),
        ),
      );
      Widget frame(Widget child) => MaterialApp(
        builder: (context, body) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: Directionality(textDirection: TextDirection.rtl, child: body!),
        ),
        home: child,
      );
      await tester.pumpWidget(
        frame(OwnerActivationScreen(repository: repo, isCurrent: () => true)),
      );
      await tester.ensureVisible(find.byKey(const Key('activation_submit')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(
        frame(
          Scaffold(
            body: AdvisorActivationDialog(
              repository: repo,
              sessionToken: 'mock-advisor',
              customer: fixtureOwner,
              isCurrent: () => true,
            ),
          ),
        ),
      );
      await tester.tap(
        find.byKey(const Key('advisor_generate_activation_code')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Expires'), findsOneWidget);
      await tester.tap(find.byKey(const Key('advisor_copy_activation_code')));
      await tester.pumpAndSettle();
      expect(copied == fixtureCode, true);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Advisor ignores an issuance response from a stale session', (
    tester,
  ) async {
    var current = true;
    final response = Completer<http.Response>();
    final repo = ServiceOrderRepository(
      client: MockClient((_) => response.future),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdvisorActivationDialog(
            repository: repo,
            sessionToken: 'mock-advisor',
            customer: fixtureOwner,
            isCurrent: () => current,
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('advisor_generate_activation_code')));
    await tester.pump();
    current = false;
    response.complete(
      http.Response(
        '{"activationToken":"$fixtureCode","expiresAt":"2030-12-20T15:00:00Z"}',
        201,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('advisor_copy_activation_code')), findsNothing);
    expect(find.text(fixtureCode), findsNothing);
  });

  test('Advisor eligibility excludes inactive and linked customers', () {
    AdvisorCustomerOption owner(Map<String, dynamic> flags) =>
        AdvisorCustomerOption.fromJson({
          'customerId': 1,
          'fullName': 'Mock owner',
          'vehicles': [],
          ...flags,
        });
    expect(owner({'isActive': true, 'hasLogin': false}).canActivate, true);
    expect(owner({'isActive': false, 'hasLogin': false}).canActivate, false);
    expect(owner({'hasLogin': true}).canActivate, false);
    expect(owner({'username': 'mock_owner'}).canActivate, false);
  });
}

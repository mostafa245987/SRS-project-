import 'dart:convert';

import 'package:car_maintenance_app/src/app/admin_workspace_screen.dart';
import 'package:car_maintenance_app/src/app/advisor_intake_screen.dart';
import 'package:car_maintenance_app/src/app/app.dart';
import 'package:car_maintenance_app/src/app/customer_home_screen.dart';
import 'package:car_maintenance_app/src/app/login_screen.dart';
import 'package:car_maintenance_app/src/app/technician_orders_screen.dart';
import 'package:car_maintenance_app/src/storage/auth_repository.dart';
import 'package:car_maintenance_app/src/storage/service_order_repository.dart';
import 'package:car_maintenance_app/src/storage/storage_service.dart';
import 'package:car_maintenance_app/src/styles/customer_home_appearance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const themeButton = Key('app_appearance_button');

void main() {
  for (final (role, screen) in <(String, Type)>[
    ('CUSTOMER', CustomerHomeScreen),
    ('SERVICE_ADVISOR', AdvisorIntakeScreen),
    ('TECHNICIAN', TechnicianOrdersScreen),
    ('ADMIN', AdminWorkspaceScreen),
  ]) {
    testWidgets('Dark selection reaches $role and can be switched back', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final authClient = MockClient((request) async {
        expect(request.url.path, '/api/v1/auth/login');
        return http.Response(
          jsonEncode({
            'token': 'theme-test-only',
            'user': {
              'userId': 40,
              'username': 'theme_fixture',
              'fullName': 'Theme Fixture',
              'role': role,
            },
          }),
          200,
        );
      });
      final dataClient = MockClient((request) async {
        final path = request.url.path;
        return http.Response(
          jsonEncode(switch (path) {
            '/api/v1/customer/home' => {
              'vehicle': null,
              'activeOrder': null,
              'upcomingAppointment': null,
            },
            '/api/v1/admin/overview' => {
              'statusCounts': {'PENDING': 1},
              'overdueOrders': [],
              'lowStockParts': [],
            },
            _ => {
              'orders': [],
              'customers': [],
              'appointments': [],
              'technicians': [],
            },
          }),
          200,
        );
      });
      await tester.pumpWidget(
        CarMaintenanceApp(
          storage: StorageService(
            auth: AuthRepository(client: authClient),
            serviceOrders: ServiceOrderRepository(client: dataClient),
          ),
        ),
      );
      expect(
        Theme.of(tester.element(find.byType(LoginScreen))).brightness,
        Brightness.dark,
      );
      await tester.tap(find.byKey(themeButton));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Use dark theme'), findsOneWidget);
      await tester.tap(find.byKey(themeButton));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(LoginScreen))).brightness,
        Brightness.dark,
      );
      expect(find.byTooltip('Use light theme'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('login_username_field')),
        'theme_fixture',
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'fixture-only',
      );
      final submit = find.byKey(const Key('login_submit_button'));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.byType(screen), findsOneWidget);
      final scaffold = find
          .descendant(of: find.byType(screen), matching: find.byType(Scaffold))
          .first;
      expect(Theme.of(tester.element(scaffold)).brightness, Brightness.dark);
      expect(
        Theme.of(tester.element(scaffold)).scaffoldBackgroundColor,
        screen == CustomerHomeScreen
            ? CustomerHomeAppearance.midnight
            : CustomerHomeAppearance.night,
      );
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(themeButton));
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(scaffold)).brightness, Brightness.light);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Appearance follows Demo Mode without any live sign-in', (
    tester,
  ) async {
    await tester.pumpWidget(const CarMaintenanceApp());
    await tester.pumpAndSettle();
    final demo = find.byKey(const Key('open_demo_mode_button'));
    await tester.ensureVisible(demo);
    await tester.tap(demo);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('demo_data_badge')), findsOneWidget);
    expect(find.byTooltip('Use light theme'), findsOneWidget);
    expect(
      Theme.of(tester.element(find.byType(CustomerHomeScreen))).brightness,
      Brightness.dark,
    );
    expect(tester.takeException(), isNull);
  });
}

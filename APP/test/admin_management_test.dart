import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:car_maintenance_app/src/app/admin_workspace_screen.dart';
import 'package:car_maintenance_app/src/storage/admin_section.dart';
import 'package:car_maintenance_app/src/storage/auth_repository.dart';
import 'package:car_maintenance_app/src/storage/service_order_repository.dart';
import 'package:car_maintenance_app/src/styles/app_theme.dart';
import 'package:car_maintenance_app/src/utils/app_enums.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Finder control(String k) => find.byKey(Key(k));
Future<void> tap(WidgetTester t, String name) async {
  final f = control(name);
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> enter(WidgetTester t, String name, String text) async {
  final f = control('admin_$name');
  await t.ensureVisible(f);
  await t.enterText(f, text);
  await t.pumpAndSettle();
}

class MockAdmin {
  final rows = <Map<String, dynamic>>[];
  final saves = <Map<String, dynamic>>[];
  final paths = <String>[];
  bool active = true;
  bool duplicate = false;
  Completer<http.Response>? delayed;
  late final repository = ServiceOrderRepository(
    baseUrl: 'http://localhost',
    client: MockClient((r) async {
      final path = r.url.path;
      paths.add(path);
      http.Response result(Object data, [int code = 200]) =>
          http.Response(jsonEncode(data), code);
      if (path.endsWith('/overview')) {
        return result({
          'statusCounts': {'WAITING_FOR_PARTS': 23, 'PENDING': 8},
          'lowStockParts': [],
          'overdueOrders': [],
        });
      }
      final section = AdminSection.values.singleWhere(
        (s) => path.contains('/admin/${s.path}'),
      );
      if (r.method == 'GET') {
        if (delayed != null) return delayed!.future;
        return result({section.listField: rows});
      }
      final data = jsonDecode(r.body) as Map<String, dynamic>;
      saves.add({...data}..remove('password'));
      if (delayed != null) return delayed!.future;
      if (duplicate) return result({'error': 'partNumber already exists'}, 409);
      if (r.method == 'POST') {
        rows.add(
          {section.idField: 7, 'isActive': true, ...data}..remove('password'),
        );
        return result({}, 201);
      }
      expect(r.method, 'PATCH');
      expect(path, '/api/v1/admin/${section.path}/7');
      rows.single.addAll(data);
      return result({});
    }),
  );

  Future<void> open(
    WidgetTester t, {
    int generation = 1,
    UserRole role = UserRole.admin,
    bool small = true,
  }) async {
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
        home: AdminWorkspaceScreen(
          session: AuthSession(
            token: 'mock',
            userId: 42,
            username: 'mock',
            role: role,
            fullName: 'Mock Admin',
          ),
          sessionGeneration: generation,
          repository: repository,
          isSessionActive: (gen, id) => active && gen == generation && id == 42,
          onSignOut: () {},
        ),
      ),
    );
    await t.pumpAndSettle();
  }
}

void main() {
  testWidgets(
    'RTL 320x568 1.6x exact service creation, validation, intervals and deactivation',
    (t) async {
      final h = MockAdmin();
      await h.open(t);
      await tap(t, 'admin_open_service-types');
      expect(find.textContaining('No records'), findsOneWidget);
      await tap(t, 'admin_add');
      await enter(t, 'name', 'Oil service');
      await enter(t, 'intervalKm', '5000');
      await enter(t, 'intervalDays', '90');
      for (final value in ['-2', '0.001', '10000000000.00', '1e2']) {
        await enter(t, 'standardPrice', value);
        await tap(t, 'admin_save');
        expect(h.saves, isEmpty);
      }
      await enter(t, 'standardPrice', '9999999999.99');
      await tap(t, 'admin_save');
      expect(h.saves.single['standardPrice'], '9999999999.99');
      expect(find.text('EGP 9999999999.99'), findsOneWidget);
      await tap(t, 'edit_service-types_7');
      await enter(t, 'standardPrice', '0001.2');
      await tap(t, 'admin_active');
      await tap(t, 'admin_save');
      expect(h.saves.last, containsPair('isActive', false));
      expect(h.saves.last['standardPrice'], '1.20');
      expect(h.saves.last['intervalDays'], 90);
      expect(h.saves.last['intervalKm'], 5000);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'RTL 320x568 1.6x part edit keeps stock read-only and handles duplicate code',
    (t) async {
      final h = MockAdmin()..duplicate = true;
      h.rows.add({
        'partId': 7,
        'name': 'Long replacement filter name',
        'partNumber': 'QA12',
        'unitPrice': '19.99',
        'quantityInStock': 11,
        'reorderLevel': 5,
        'isActive': true,
      });
      await h.open(t);
      await tap(t, 'admin_open_parts');
      await tap(t, 'edit_parts_7');
      expect(control('admin_quantityInStock'), findsNothing);
      expect(find.textContaining('On hand: 11'), findsOneWidget);
      for (final invalid in ['-1', '2.5']) {
        await enter(t, 'reorderLevel', invalid);
        await tap(t, 'admin_save');
        expect(h.saves, isEmpty);
      }
      await enter(t, 'reorderLevel', '0');
      await enter(t, 'unitPrice', '0.01');
      await tap(t, 'admin_save');
      expect(find.text('partNumber already exists'), findsOneWidget);
      h.duplicate = false;
      await enter(t, 'partNumber', 'QA123');
      await tap(t, 'admin_active');
      await tap(t, 'admin_save');
      expect(h.saves.last, {
        'partNumber': 'QA123',
        'name': 'Long replacement filter name',
        'unitPrice': '0.01',
        'reorderLevel': 0,
        'isActive': false,
      });
      expect(h.rows.single['quantityInStock'], 11);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'RTL 320x568 1.6x provision employee then change role and deactivate',
    (t) async {
      final h = MockAdmin();
      await h.open(t);
      await tap(t, 'admin_open_employees');
      await tap(t, 'admin_add');
      expect(
        t
            .widget<TextField>(
              find.descendant(
                of: control('admin_password'),
                matching: find.byType(TextField),
              ),
            )
            .obscureText,
        isTrue,
      );
      await enter(t, 'fullName', 'QA Employee');
      await enter(t, 'username', 'mockuser');
      await enter(t, 'email', 'mock@example.invalid');
      await enter(
        t,
        'password',
        Random.secure().nextInt(1 << 30).toString().padLeft(10, '0'),
      );
      await tap(t, 'admin_role');
      await t.tap(find.text('Technician').last);
      await t.pumpAndSettle();
      await tap(t, 'admin_save');
      expect(h.saves.single['role'], 'TECHNICIAN');
      await tap(t, 'edit_employees_7');
      expect(control('admin_password'), findsNothing);
      await tap(t, 'admin_role');
      await t.tap(find.text('Service Advisor').last);
      await t.pumpAndSettle();
      await tap(t, 'admin_active');
      await tap(t, 'admin_save');
      expect(h.saves.last, {
        'fullName': 'QA Employee',
        'role': 'SERVICE_ADVISOR',
        'isActive': false,
      });
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('own role and active status are protected', (t) async {
    final h = MockAdmin();
    h.rows.add({
      'employeeId': 7,
      'role': 'ADMIN',
      'fullName': 'Self',
      'userId': 42,
      'email': 'qa@example.invalid',
      'isActive': true,
    });
    await h.open(t, small: false);
    await tap(t, 'admin_open_employees');
    await tap(t, 'edit_employees_7');
    expect(control('admin_active'), findsNothing);
    expect(control('admin_role'), findsNothing);
  });

  testWidgets('non-admin cannot load the dashboard or directories', (t) async {
    final h = MockAdmin();
    for (final role in UserRole.values.where((r) => r != UserRole.admin)) {
      await h.open(t, role: role, small: false);
      expect(control('admin_open_parts'), findsNothing);
    }
    expect(h.paths, isEmpty);
  });

  for (final error in [true, false]) {
    testWidgets(
      'generation switch discards stale directory ${error ? "error" : "data"}',
      (t) async {
        final h = MockAdmin();
        await h.open(t, small: false);
        h.delayed = Completer<http.Response>();
        await t.tap(control('admin_open_parts'));
        await t.pump();
        expect(h.paths.last, endsWith('/parts'));
        await h.open(t, generation: 2, small: false);
        h.delayed!.complete(
          http.Response(
            error ? '{"error":"stale"}' : '{"parts":[{"name":"stale"}]}',
            error ? 403 : 200,
          ),
        );
        await t.pumpAndSettle();
        expect(find.textContaining('stale'), findsNothing);
        expect(find.text('Management'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets('logout drops response from pending save and duplicate taps', (
    t,
  ) async {
    final h = MockAdmin();
    await h.open(t, small: false);
    await tap(t, 'admin_open_parts');
    await tap(t, 'admin_add');
    await enter(t, 'name', 'Pad');
    await enter(t, 'partNumber', 'QA');
    await enter(t, 'unitPrice', '19');
    await enter(t, 'reorderLevel', '2');
    h.delayed = Completer<http.Response>();
    await tap(t, 'admin_save');
    expect(t.widget<FilledButton>(control('admin_save')).onPressed, isNull);
    expect(h.saves.single.containsKey('quantityInStock'), isFalse);
    h.active = false;
    h.delayed!.complete(http.Response('{"error":"stale"}', 409));
    await t.pumpAndSettle();
    expect(find.textContaining('stale'), findsNothing);
  });
}

import 'dart:async';

import 'package:drivecare/api/models.dart';
import 'package:drivecare/app_state.dart';
import 'package:drivecare/screens/admin/admin_staff_screen.dart';
import 'package:drivecare/screens/advisor/advisor_customers_screen.dart';
import 'package:drivecare/screens/advisor/advisor_desk_screen.dart';
import 'package:drivecare/screens/advisor/advisor_order_detail_screen.dart';
import 'package:drivecare/screens/parts_screen.dart';
import 'package:drivecare/screens/technician/tech_diagnostics_screen.dart';
import 'package:drivecare/screens/technician/tech_job_detail_screen.dart';
import 'package:drivecare/screens/technician/tech_jobs_screen.dart';
import 'package:drivecare/shells/admin_shell.dart';
import 'package:drivecare/shells/advisor_shell.dart';
import 'package:drivecare/shells/customer_shell.dart';
import 'package:drivecare/shells/role_shell.dart';
import 'package:drivecare/shells/technician_shell.dart';
import 'package:drivecare/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support/fake_backend.dart';

Widget harness(AppState state, Widget home) => AppScope(
  state: state,
  child: MaterialApp(theme: AppTheme.dark, home: home),
);

Widget body(AppState state, Widget child) => AppScope(
  state: state,
  child: MaterialApp(
    theme: AppTheme.dark,
    home: Scaffold(
      backgroundColor: AppTheme.dark.scaffoldBackgroundColor,
      body: child,
    ),
  ),
);

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> bigSurface(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(900, 2200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

AdvisorOrder pendingAdvisorOrder() => AdvisorOrder.fromJson({
  'serviceOrderId': 144,
  'orderNumber': 'SO-2026-0144',
  'status': 'PENDING',
  'customerName': 'Mona Ali',
  'plateNumber': 'LMN 7712',
  'vehicleName': '2023 Nissan Sunny',
  'reportedProblem': 'Engine light on.',
  'estimateApproved': false,
});

void main() {
  testWidgets('the four demo roles load four different shells', (tester) async {
    final cases = <UserRole, Type>{
      UserRole.customer: CustomerShell,
      UserRole.technician: TechnicianShell,
      UserRole.serviceAdvisor: AdvisorShell,
      UserRole.admin: AdminShell,
    };
    for (final entry in cases.entries) {
      final state = AppState()..enterDemoMode(role: entry.key);
      await tester.pumpWidget(harness(state, const RoleShell()));
      await tester.pump();
      expect(find.byType(entry.value), findsOneWidget);
      final distinct = switch (entry.key) {
        UserRole.customer => 'Services',
        UserRole.technician => 'Workbench',
        UserRole.serviceAdvisor => 'Desk',
        UserRole.admin => 'Overview',
      };
      expect(find.text(distinct), findsWidgets);
      for (final other in cases.keys.where((role) => role != entry.key)) {
        final otherLabel = switch (other) {
          UserRole.customer => 'Services',
          UserRole.technician => 'Workbench',
          UserRole.serviceAdvisor => 'Desk',
          UserRole.admin => 'Overview',
        };
        expect(find.text(otherLabel), findsNothing);
      }
    }
  });

  testWidgets('the customer shell has no technician diagnostics entry', (
    tester,
  ) async {
    await bigScreen(tester);
    final state = AppState()..enterDemoMode();
    await tester.pumpWidget(harness(state, const CustomerShell()));
    await settle(tester);
    expect(find.text('Diagnostics'), findsNothing);
    expect(find.byKey(const Key('customer_shell')), findsOneWidget);
    expect(find.text('Ask AutoCare'), findsWidgets);
  });

  testWidgets('switching through all four demo roles sends no requests', (
    tester,
  ) async {
    final backend = FakeBackend();
    final state = AppState(api: backend.api());
    for (final role in const [
      UserRole.customer,
      UserRole.technician,
      UserRole.serviceAdvisor,
      UserRole.admin,
    ]) {
      state.enterDemoMode(role: role);
      await tester.pumpWidget(harness(state, const RoleShell()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(backend.count, 0);
  });

  testWidgets('the technician jobs list shows assigned orders', (tester) async {
    final state = AppState()..enterDemoMode(role: UserRole.technician);
    await tester.pumpWidget(harness(state, const TechnicianJobsScreen()));
    await tester.pump();
    expect(find.byKey(const Key('tech_job_142')), findsOneWidget);
    expect(find.text('2022 Toyota Corolla'), findsWidgets);
  });

  testWidgets('FR-08: the technician can start an approved order', (
    tester,
  ) async {
    await bigSurface(tester);
    final backend = FakeBackend()
      ..role = 'TECHNICIAN'
      ..workStatus = 'PENDING';
    final state = await backend.signIn();
    await tester.pumpWidget(
      harness(
        state,
        const TechJobDetailScreen(serviceOrderId: 142, orderNumber: 'SO-2026-0142'),
      ),
    );
    await settle(tester);

    await tester.tap(find.text('Start service').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_start_job')));
    await settle(tester);

    expect(
      backend.countOf('PATCH', '/api/v1/technician/orders/142/status'),
      1,
    );
  });

  testWidgets('FR-09: a work log saves through the real route', (tester) async {
    await bigSurface(tester);
    final backend = FakeBackend()
      ..role = 'TECHNICIAN'
      ..workStatus = 'IN_SERVICE';
    final state = await backend.signIn();
    await tester.pumpWidget(
      harness(state, const TechJobDetailScreen(serviceOrderId: 142)),
    );
    await settle(tester);

    await tester.enterText(
      find.byKey(const Key('work_activity')),
      'Replaced front pads.',
    );
    await tester.tap(find.text('Save log'));
    await settle(tester);

    expect(
      backend.countOf('POST', '/api/v1/technician/orders/142/work-logs'),
      1,
    );
    expect(backend.requestBodies.last, contains('Replaced front pads.'));
  });

  testWidgets('AI diagnostics is labelled as a sensor finding', (tester) async {
    await bigSurface(tester);
    final backend = FakeBackend()
      ..role = 'TECHNICIAN'
      ..workStatus = 'IN_SERVICE';
    final state = await backend.signIn();
    await tester.pumpWidget(
      body(state, const TechnicianDiagnosticsScreen(serviceOrderId: 142)),
    );
    await settle(tester);

    expect(find.text('Sensor-based finding (AI-assisted)'), findsWidgets);

    await tester.tap(find.text('Run scan'));
    await settle(tester);

    expect(find.byKey(const Key('scan_result')), findsOneWidget);
    expect(
      backend.countOf(
        'POST',
        '/api/v1/technician/diagnostics-demo/engine',
      ),
      1,
    );
  });

  testWidgets('diagnostics fails closed on 503', (tester) async {
    await bigSurface(tester);
    final backend = FakeBackend()
      ..role = 'TECHNICIAN'
      ..workStatus = 'IN_SERVICE'
      ..diagnosticsStatus = 503;
    final state = await backend.signIn();
    await tester.pumpWidget(
      body(state, const TechnicianDiagnosticsScreen(serviceOrderId: 142)),
    );
    await settle(tester);

    expect(find.byKey(const Key('scan_unavailable')), findsOneWidget);
    expect(find.byKey(const Key('scan_result')), findsNothing);
  });

  testWidgets('the technician runs the engine model scan', (tester) async {
    await bigSurface(tester);
    final backend = FakeBackend()
      ..role = 'TECHNICIAN'
      ..workStatus = 'IN_SERVICE';
    final state = await backend.signIn();
    await tester.pumpWidget(
      body(state, const TechnicianDiagnosticsScreen(serviceOrderId: 142)),
    );
    await settle(tester);

    await tester.tap(find.text('Run scan'));
    await settle(tester);

    expect(
      backend.countOf('POST', '/api/v1/technician/diagnostics-demo/engine'),
      1,
    );
    expect(find.byKey(const Key('scan_result')), findsOneWidget);
  });

  testWidgets('copy to notes fills a draft and never saves it', (tester) async {
    await bigSurface(tester);
    final backend = FakeBackend();
    final state = AppState(api: backend.api())
      ..enterDemoMode(role: UserRole.technician);
    await tester.pumpWidget(
      harness(state, const TechJobDetailScreen(serviceOrderId: 142)),
    );
    await settle(tester);

    await tester.tap(find.text('Sensor-based finding (AI-assisted)').first);
    await tester.pumpAndSettle();
    expect(find.byType(TechnicianDiagnosticsScreen), findsOneWidget);

    await tester.tap(find.text('Run scan'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('copy_to_notes')));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(
      find.byKey(const Key('work_diagnostic')),
    );
    expect(field.controller!.text, contains('AI-assisted'));
    expect(backend.countOf('POST', '/api/v1/technician/orders/142/work-logs'), 0);
  });

  testWidgets('a session change discards a late technician reply', (
    tester,
  ) async {
    final backend = FakeBackend()..role = 'TECHNICIAN';
    final completer = Completer<http.Response>();
    backend.workResponder = () => completer.future;
    final state = await backend.signIn();
    await tester.pumpWidget(
      harness(state, const TechJobDetailScreen(serviceOrderId: 142)),
    );
    await tester.pump();

    state.signOut();
    await tester.pump();

    completer.complete(
      jsonResponse({
        'order': {
          'serviceOrderId': 142,
          'orderNumber': 'SO-2026-0142',
          'status': 'IN_SERVICE',
          'plateNumber': 'ABC 8291',
          'vehicleName': '2022 Toyota Corolla',
          'reportedProblem': 'STALE REPLY',
          'canEditWork': true,
        },
        'items': [],
        'workLogs': [],
      }),
    );
    await settle(tester);

    expect(find.text('STALE REPLY'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('the advisor desk shows the four pipeline stages', (
    tester,
  ) async {
    await bigScreen(tester);
    final state = AppState()..enterDemoMode(role: UserRole.serviceAdvisor);
    await tester.pumpWidget(
      harness(state, AdvisorDeskScreen(onOpenTab: (_) {})),
    );
    await tester.pump();
    expect(find.text('Pending / Checked in'), findsOneWidget);
    expect(find.text('Awaiting approval / parts'), findsOneWidget);
    expect(find.text('Completed / Ready'), findsOneWidget);
    expect(find.text("Today's appointments"), findsOneWidget);
  });

  testWidgets('advisor cancel asks for a reason and posts it', (tester) async {
    await bigScreen(tester);
    final backend = FakeBackend()..role = 'SERVICE_ADVISOR';
    final state = await backend.signIn();
    await tester.pumpWidget(
      harness(
        state,
        Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        AdvisorOrderDetailScreen(order: pendingAdvisorOrder()),
                  ),
                ),
                child: const Text('OPEN'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cancel order'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('cancel_reason')),
      'Customer request',
    );
    await tester.tap(find.byKey(const Key('confirm_cancel')));
    await settle(tester);

    expect(
      backend.countOf(
        'POST',
        '/api/v1/service-orders/144/cancel',
      ),
      1,
    );
    expect(backend.requestBodies.last, contains('Customer request'));
  });

  testWidgets('advisor can edit a customer and deactivate the account', (
    tester,
  ) async {
    await bigScreen(tester);
    final backend = FakeBackend()..role = 'SERVICE_ADVISOR';
    final state = await backend.signIn();
    final customer = StaffCustomer.fromJson({
      'customerId': 11,
      'fullName': 'Mona Ali',
      'phone': '0100 111 2233',
      'email': 'mona@example.com',
      'isActive': true,
      'vehicles': [
        {
          'vehicleId': 31,
          'plateNumber': 'LMN 7712',
          'make': 'Nissan',
          'model': 'Sunny',
          'modelYear': 2023,
          'currentOdometerKm': 21400,
        },
      ],
    });
    await tester.pumpWidget(
      harness(state, AdvisorCustomerDetailScreen(customer: customer)),
    );
    await settle(tester);

    await tester.enterText(
      find.byKey(const Key('customer_name')),
      'Mona Ali Hassan',
    );
    await tester.tap(find.text('Save'));
    await settle(tester);

    expect(
      backend.countOf('PATCH', '/api/v1/advisor/customers/11'),
      1,
    );
    expect(backend.requestBodies.last, contains('Mona Ali Hassan'));

    await tester.tap(find.text('Deactivate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deactivate').last);
    await settle(tester);

    expect(
      backend.countOf('POST', '/api/v1/advisor/customers/11/deactivate'),
      1,
    );
  });

  testWidgets('advisor can book an appointment for a customer', (tester) async {
    await bigScreen(tester);
    final backend = FakeBackend()..role = 'SERVICE_ADVISOR';
    final state = await backend.signIn();
    final customer = StaffCustomer.fromJson({
      'customerId': 11,
      'fullName': 'Mona Ali',
      'phone': '0100 111 2233',
      'isActive': true,
      'vehicles': [
        {
          'vehicleId': 31,
          'plateNumber': 'LMN 7712',
          'make': 'Nissan',
          'model': 'Sunny',
          'modelYear': 2023,
          'currentOdometerKm': 21400,
        },
      ],
    });
    await tester.pumpWidget(
      harness(state, AdvisorCustomerDetailScreen(customer: customer)),
    );
    await settle(tester);

    await tester.tap(find.byKey(const Key('booking_service')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Oil change').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Confirm Appointment'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK').last);
    await tester.pumpAndSettle();

    expect(backend.countOf('POST', '/api/v1/appointments'), 1);
  });

  testWidgets('the admin staff row for the signed-in admin is locked', (
    tester,
  ) async {
    await bigScreen(tester);
    final state = AppState()..enterDemoMode(role: UserRole.admin);
    await tester.pumpWidget(body(state, const AdminStaffScreen()));
    await tester.pump();

    final selfEdit = tester.widget<IconButton>(
      find.byKey(const Key('edit_staff_1')),
    );
    expect(selfEdit.onPressed, isNull);

    final otherEdit = tester.widget<IconButton>(
      find.byKey(const Key('edit_staff_3')),
    );
    expect(otherEdit.onPressed, isNotNull);
  });

  testWidgets('admin sees a clear message when the server rejects a change', (
    tester,
  ) async {
    await bigScreen(tester);
    final backend = FakeBackend()
      ..role = 'ADMIN'
      ..employeeUpdateStatus = 403;
    final state = await backend.signIn();
    await tester.pumpWidget(body(state, const AdminStaffScreen()));
    await settle(tester);

    await tester.tap(find.byKey(const Key('edit_staff_3')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await settle(tester);

    expect(find.text('The server rejected this change.'), findsOneWidget);
  });

  testWidgets('the advisor restocks a part through the real route', (
    tester,
  ) async {
    await bigScreen(tester);
    final backend = FakeBackend()..role = 'SERVICE_ADVISOR';
    final state = await backend.signIn();
    await tester.pumpWidget(body(state, const PartsScreen(mode: PartsMode.advisor)));
    await settle(tester);

    expect(find.text('Front ceramic brake pad set'), findsOneWidget);

    await tester.tap(find.byKey(const Key('restock_1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('restock_quantity')), '10');
    await tester.tap(find.byKey(const Key('restock_confirm')));
    await settle(tester);

    expect(backend.countOf('POST', '/api/v1/advisor/parts/1/restock'), 1);
    expect(backend.requestBodies.last, contains('"quantity":10'));
  });

  testWidgets('the admin adds a part through the real route', (tester) async {
    await bigScreen(tester);
    final backend = FakeBackend()..role = 'ADMIN';
    final state = await backend.signIn();
    await tester.pumpWidget(body(state, const PartsScreen(mode: PartsMode.admin)));
    await settle(tester);

    await tester.tap(find.byKey(const Key('add_part')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('new_part_number')), 'BAT-70A');
    await tester.enterText(find.byKey(const Key('new_part_name')), 'Battery 70 Ah');
    await tester.enterText(find.byKey(const Key('new_part_price')), '3200.00');
    await tester.enterText(find.byKey(const Key('new_part_reorder')), '2');
    await tester.enterText(find.byKey(const Key('new_part_stock')), '4');
    await tester.tap(find.byKey(const Key('new_part_save')));
    await settle(tester);

    expect(backend.countOf('POST', '/api/v1/admin/parts'), 1);
    expect(backend.requestBodies.last, contains('"partNumber":"BAT-70A"'));
  });

  testWidgets('the technician requests a part on the job', (tester) async {
    await bigScreen(tester);
    final backend = FakeBackend()
      ..role = 'TECHNICIAN'
      ..workStatus = 'IN_SERVICE';
    final state = await backend.signIn();
    await tester.pumpWidget(
      body(state, const TechJobDetailScreen(serviceOrderId: 142)),
    );
    await settle(tester);

    await tester.tap(find.byKey(const Key('request_part')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('part_picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Oil filter · OIL-FLT-114').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('part_quantity')), '2');
    await tester.tap(find.byKey(const Key('confirm_request_part')));
    await settle(tester);

    expect(backend.countOf('POST', '/api/v1/service-orders/142/parts'), 1);
    expect(backend.requestBodies.last, contains('"partId":2'));
    expect(backend.requestBodies.last, contains('"quantityRequested":2'));
  });

  testWidgets('admin can create a staff account', (tester) async {
    await bigScreen(tester);
    final backend = FakeBackend()..role = 'ADMIN';
    final state = await backend.signIn();
    await tester.pumpWidget(body(state, const AdminStaffScreen()));
    await settle(tester);

    await tester.tap(find.text('Add staff account'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('staff_full_name')),
      'New Staff',
    );
    await tester.enterText(find.byKey(const Key('staff_username')), 'new.staff');
    await tester.enterText(
      find.byKey(const Key('staff_password')),
      'secret123',
    );
    await tester.enterText(
      find.byKey(const Key('staff_email')),
      'new@example.com',
    );
    await tester.tap(find.text('Create staff account').last);
    await settle(tester);

    expect(backend.countOf('POST', '/api/v1/admin/employees'), 1);
  });
}

Future<void> bigScreen(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(900, 2200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

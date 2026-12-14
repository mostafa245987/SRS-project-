import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:car_maintenance_app/src/app/technician_orders_screen.dart';
import 'package:car_maintenance_app/src/storage/service_order_repository.dart';
import 'package:car_maintenance_app/src/utils/app_enums.dart';

import 'gallery.dart' as demo;

class DelayedOrders extends demo.PreviewRepository {
  final first = Completer<List<TechnicianOrderSummary>>();
  int reads = 0;
  @override
  Future<List<TechnicianOrderSummary>> fetchTechnicianOrders({
    required String token,
  }) => ++reads == 1 ? first.future : Future.value([]);
}

void main() {
  for (final dark in [true, false]) {
    for (final ar in [true, false]) {
      testWidgets(
        'Staff, sign-in and activation 320x568 1.6 dark=$dark ar=$ar',
        (t) async {
          t.view.physicalSize = const Size(320, 568);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.reset);
          for (final name in demo.staffPages) {
            await t.pumpWidget(demo.render(name, dark, ar, true));
            await t.pumpAndSettle();
            expect(find.byType(Scaffold), findsWidgets);
            if (name == 'signin') {
              final button = find.byKey(const Key('login_submit_button'));
              await t.ensureVisible(button);
              await t.tap(button);
              await t.pumpAndSettle();
              expect(
                find.text(
                  ar
                      ? 'أدخل اسم المستخدم وكلمة المرور.'
                      : 'Enter both username and password.',
                ),
                findsOneWidget,
              );
            }
            if (name == 'activation') {
              final button = find.byKey(const Key('activation_submit'));
              await t.ensureVisible(button);
              await t.tap(button);
              await t.pumpAndSettle();
              expect(
                find.text(ar ? 'أدخل الرمز كاملًا.' : 'Enter the full code.'),
                findsOneWidget,
              );
            }
            if (name == 'technician') {
              expect(
                find.text(ar ? 'بانتظار قطع الغيار' : 'Waiting for Parts'),
                findsWidgets,
              );
            }
            if (name == 'admin') {
              expect(
                find.text(ar ? 'الموظفون والأدوار' : 'Employees & roles'),
                findsOneWidget,
              );
            }
            if (name == 'advisor') {
              expect(
                find.text(ar ? 'بحث عن عميل' : 'Find customer'),
                findsOneWidget,
              );
            }
          }
        },
      );
    }
  }
  testWidgets('Arabic technician discards previous session response', (
    t,
  ) async {
    final repo = DelayedOrders();
    var generation = 1;
    Widget active() => TechnicianOrdersScreen(
      session: demo.staff(UserRole.technician),
      repository: repo,
      sessionGeneration: generation,
      isSessionActive: (g, id) => g == generation && id == 5,
      onSignOut: () {},
    );
    final child = ValueNotifier<Widget>(active());
    addTearDown(child.dispose);
    await t.pumpWidget(
      demo.render(
        'technician',
        true,
        true,
        false,
        override: ValueListenableBuilder<Widget>(
          valueListenable: child,
          builder: (_, w, _) => w,
        ),
      ),
    );
    generation++;
    child.value = active();
    await t.pumpAndSettle();
    repo.first.complete(await demo.repo.fetchTechnicianOrders(token: 'mock'));
    await t.pumpAndSettle();
    expect(repo.reads, 2);
    expect(find.textContaining('SO-2026'), findsNothing);
    expect(find.text('لا توجد أوامر صيانة مسندة'), findsOneWidget);
  });
}

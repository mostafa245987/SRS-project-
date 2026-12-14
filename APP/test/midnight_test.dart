import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:car_maintenance_app/src/app/app.dart';
import 'package:car_maintenance_app/src/styles/appearance_scope.dart';
import 'package:car_maintenance_app/src/styles/app_theme.dart';
import 'package:car_maintenance_app/src/storage/mock_customer_home_data.dart';
import 'package:car_maintenance_app/src/app/customer_home_screen.dart';

import 'gallery.dart' as gallery;

void main() {
  testWidgets(
    'Dark English first launch, switch and restore each preference pair',
    (t) async {
      await t.pumpWidget(const CarMaintenanceApp(initialDemoMode: true));
      await t.pumpAndSettle();
      final title = find.byType(CustomerHomeScreen);
      expect(Theme.of(t.element(title)).brightness, Brightness.dark);
      expect(Localizations.localeOf(t.element(title)).languageCode, 'en');
      await t.tap(find.byKey(const Key('language_button')));
      await t.pumpAndSettle();
      expect(find.text('وقت الاستلام المتوقع'), findsOneWidget);
      await t.tap(find.byKey(const Key('app_appearance_button')));
      await t.pumpAndSettle();
      expect(Theme.of(t.element(title)).brightness, Brightness.light);
      for (final dark in [true, false]) {
        for (final ar in [true, false]) {
          final saved = UiPreferences(dark: dark, arabic: ar).encoded;
          await t.pumpWidget(
            CarMaintenanceApp(
              key: UniqueKey(),
              initialDemoMode: true,
              preferences: UiPreferences.decode(saved),
            ),
          );
          await t.pumpAndSettle();
          expect(
            Theme.of(t.element(title)).brightness,
            dark ? Brightness.dark : Brightness.light,
          );
          expect(
            Localizations.localeOf(t.element(title)).languageCode,
            ar ? 'ar' : 'en',
          );
        }
      }
    },
  );
  testWidgets('Reduced motion renders the final gauge immediately', (t) async {
    await t.pumpWidget(
      gallery.render('home', true, false, false, reduced: true),
    );
    await t.pump();
    expect(find.byKey(const Key('dashboard_service_dial')), findsOneWidget);
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
  });
  test('Composited contrast on both surfaces', () {
    double ratio(Color fg, Color bg) {
      final a = Color.alphaBlend(fg, bg).computeLuminance() + .05,
          b = bg.computeLuminance() + .05;
      return a > b ? a / b : b / a;
    }

    for (final theme in [AppTheme.darkTheme, AppTheme.lightTheme]) {
      final p = theme.extension<AutoCarePalette>()!;
      for (final bg in [p.surface, p.canvas]) {
        for (final color in [p.text, p.muted, p.accent]) {
          expect(ratio(color, bg), greaterThanOrEqualTo(4.5));
        }
        expect(ratio(p.ring, bg), greaterThanOrEqualTo(3));
      }
      for (final (a, b) in [
        (p.onAction, p.actionFill),
        (p.amberFg, p.amberBg),
        (p.emeraldFg, p.emeraldBg),
        (p.inServiceFg, p.inServiceBg),
        (p.muted, p.inset),
      ]) {
        expect(ratio(a, b), greaterThanOrEqualTo(4.5));
      }
    }
  });
  for (final dark in [true, false]) {
    for (final ar in [true, false]) {
      testWidgets('Customer routes 320x568 1.6 dark=$dark ar=$ar', (t) async {
        t.view.physicalSize = const Size(320, 568);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(gallery.render('home', dark, ar, true));
        await t.pumpAndSettle();
        for (final id in ['ABC 4821', 'SO-2026-0142']) {
          expect(
            t.widget<Text>(find.text(id)).textDirection,
            TextDirection.ltr,
          );
        }
        for (final i in [1, 2, 3]) {
          t
              .widget<NavigationBar>(find.byType(NavigationBar))
              .onDestinationSelected!(i);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          if (i == 1) {
            final submit = find.byKey(const Key('booking_submit_button'));
            await t.ensureVisible(submit);
            await t.tap(submit);
            await t.pumpAndSettle();
            expect(
              find.text(
                ar
                    ? 'اختر خدمة واحدة على الأقل.'
                    : 'Select at least one service type.',
              ),
              findsOneWidget,
            );
          }
        }
        await t.tap(find.byKey(const Key('customer_notifications_button')));
        await t.pumpAndSettle();
        expect(find.text(ar ? 'الإشعارات' : 'Notifications'), findsOneWidget);
        await t.pumpWidget(gallery.render('details', dark, ar, true));
        await t.pumpAndSettle();
        expect(
          find.text(ar ? '\u2066SO-2026-0142\u2069' : 'SO-2026-0142'),
          findsOneWidget,
        );
        expect(t.takeException(), isNull);
        await t.pumpWidget(gallery.render('invoice', dark, ar, true));
        await t.pumpAndSettle();
        expect(
          find.text(ar ? '\u2066INV-2026-0142\u2069' : 'INV-2026-0142'),
          findsOneWidget,
        );
        expect(find.text(ar ? 'غير مدفوعة' : 'Unpaid'), findsOneWidget);
        expect(t.takeException(), isNull);
        for (final scenario in [
          CustomerHomeScenario.noVehicle,
          CustomerHomeScenario.waitingForPartsUnknownEta,
        ]) {
          await t.pumpWidget(
            gallery.render(
              'home',
              dark,
              ar,
              true,
              override: CustomerHomeScreen(initialScenario: scenario),
            ),
          );
          await t.pumpAndSettle();
          if (scenario == CustomerHomeScenario.noVehicle) {
            expect(
              find.text(ar ? 'أضف مركبتك الأولى' : 'Add your first vehicle'),
              findsOneWidget,
            );
          } else {
            expect(t.binding.transientCallbackCount, 0);
            expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
          }
          expect(t.takeException(), isNull);
        }
      });
    }
  }
}

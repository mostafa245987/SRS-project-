import 'dart:math' as math;

import 'package:car_maintenance_app/src/app/customer_home_screen.dart';
import 'package:car_maintenance_app/src/storage/mock_customer_home_data.dart';
import 'package:car_maintenance_app/src/styles/app_theme.dart';
import 'package:car_maintenance_app/src/styles/customer_home_appearance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const toggle = Key('customer_home_appearance_button');

BoxDecoration decoration(WidgetTester tester, String key) =>
    tester
            .widget<Container>(
              find
                  .descendant(
                    of: find.byKey(Key(key)),
                    matching: find.byType(Container),
                    matchRoot: true,
                  )
                  .first,
            )
            .decoration!
        as BoxDecoration;

Widget home({
  CustomerHomeScenario scenario = CustomerHomeScenario.activeWithEta,
  bool compact = false,
}) => MaterialApp(
  theme: AppTheme.lightTheme,
  home: Directionality(
    textDirection: compact ? TextDirection.rtl : TextDirection.ltr,
    child: MediaQuery(
      data: MediaQueryData(
        size: compact ? const Size(320, 568) : const Size(390, 844),
        textScaler: TextScaler.linear(compact ? 1.6 : 1),
        disableAnimations: compact,
      ),
      child: CustomerHomeScreen(initialScenario: scenario),
    ),
  ),
);

double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + .05) / (math.min(la, lb) + .05);
}

void main() {
  testWidgets(
    'Light remains default; dark recolors real Home cards and reverses',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(home());
      expect(decoration(tester, 'service_step_row').color, AppTheme.surface);
      expect(find.text('Today, 4:30 PM'), findsOneWidget);
      await tester.tap(find.byKey(toggle));
      await tester.pumpAndSettle();
      expect(
        decoration(tester, 'service_step_row').color,
        CustomerHomeAppearance.goldDarkSurface,
      );
      expect(
        decoration(tester, 'dashboard_service_update').color,
        CustomerHomeAppearance.goldDarkSurface,
      );
      expect(find.text('Today, 4:30 PM'), findsOneWidget);
      expect(find.text('Demo data'), findsOneWidget);
      expect(find.byTooltip('Use light Home'), findsOneWidget);
      await tester.tap(find.byKey(toggle));
      await tester.pumpAndSettle();
      expect(decoration(tester, 'service_step_row').color, AppTheme.surface);
    },
  );

  testWidgets(
    'Dark compact RTL shows paused status with no ongoing animation',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        home(
          scenario: CustomerHomeScenario.waitingForPartsUnknownEta,
          compact: true,
        ),
      );
      await tester.tap(find.byKey(toggle));
      await tester.pumpAndSettle();
      expect(find.text('Waiting for parts'), findsOneWidget);
      expect(find.text('No pickup estimate yet'), findsNothing);
      expect(tester.takeException(), isNull);
      expect(tester.binding.transientCallbackCount, 0);
      expect(find.byKey(const Key('vehicle_fact_strip')), findsOneWidget);
      expect(find.text('ABC 4821'), findsOneWidget);
      final details = find.byKey(const Key('view_service_details_button'));
      await tester.scrollUntilVisible(details, 150);
      await tester.tap(details);
      await tester.pumpAndSettle();
      expect(find.text('Demo Preview'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test('Home navigation and button use legible gold/bronze pairings', () {
    for (final base in [
      AppTheme.lightTheme,
      CustomerHomeAppearance.nightTheme(AppTheme.lightTheme),
    ]) {
      final theme = CustomerHomeAppearance.goldHomeTheme(base);
      final p = theme.extension<CustomerHomeAppearance>()!;
      final nav = theme.navigationBarTheme;
      final selected = nav.labelTextStyle!.resolve({
        WidgetState.selected,
      })!.color!;
      expect(
        contrast(selected, nav.backgroundColor!),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(selected, nav.indicatorColor!),
        greaterThanOrEqualTo(4.5),
      );
      for (final color in p.ctaGradient.colors) {
        expect(contrast(p.ctaForeground!, color), greaterThanOrEqualTo(4.5));
      }
    }
  });

  test('Dark primary, secondary, warning and error text pass contrast', () {
    const p = CustomerHomeAppearance.dark;
    expect(contrast(p.text, p.surface), greaterThanOrEqualTo(4.5));
    expect(contrast(p.muted, p.surface), greaterThanOrEqualTo(4.5));
    expect(contrast(p.accent, p.inset), greaterThanOrEqualTo(4.5));
    expect(contrast(p.warning, p.warningSurface), greaterThanOrEqualTo(4.5));
    expect(contrast(p.error, p.errorSurface), greaterThanOrEqualTo(4.5));
    for (final color in p.ctaGradient.colors) {
      expect(contrast(p.ctaForeground!, color), greaterThanOrEqualTo(4.5));
    }
  });
}

import 'package:car_maintenance_app/src/app/customer_home_screen.dart';
import 'package:car_maintenance_app/src/components/service_progress_ring.dart';
import 'package:car_maintenance_app/src/components/vehicle_visual_card.dart';
import 'package:car_maintenance_app/src/storage/mock_customer_home_data.dart';
import 'package:car_maintenance_app/src/styles/app_theme.dart';
import 'package:car_maintenance_app/src/styles/customer_home_appearance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _buildScreen({
  CustomerHomeScenario scenario = CustomerHomeScenario.activeWithEta,
  TextDirection textDirection = TextDirection.ltr,
  double textScale = 1.0,
}) {
  return MaterialApp(
    theme: AppTheme.lightTheme,
    home: Directionality(
      textDirection: textDirection,
      child: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: CustomerHomeScreen(initialScenario: scenario),
      ),
    ),
  );
}

void main() {
  group('CustomerHomeScreen Premium Service Bay layout & honest controls', () {
    testWidgets(
      'In Service shows Demo data near top, vehicle dial, fact tiles, service action and step row',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(_buildScreen());

        // Visible Demo data label near the top without scrolling.
        final demoBadge = find.byKey(const Key('demo_data_badge'));
        expect(demoBadge, findsOneWidget);
        expect(find.text('Demo data'), findsOneWidget);

        // Cohesive navy hero contents.
        expect(find.byKey(const Key('hero_status_pill')), findsOneWidget);
        expect(find.text('Estimated pickup'), findsOneWidget);
        expect(find.text('Today, 4:30 PM'), findsOneWidget);
        expect(find.byKey(const Key('technician_update_text')), findsOneWidget);
        expect(find.byType(StudioVehicleStage), findsOneWidget);
        expect(find.byKey(const Key('dashboard_service_dial')), findsOneWidget);
        expect(find.text('2 of 4'), findsOneWidget);

        // The vehicle leads; the service update stays on its own surface.
        final updateTop = tester
            .getTopLeft(find.byKey(const Key('dashboard_service_update')))
            .dy;
        final stageBottom = tester
            .getBottomLeft(find.byType(StudioVehicleStage))
            .dy;
        expect(stageBottom, lessThanOrEqualTo(updateTop));

        final facts = find.byKey(const Key('vehicle_fact_strip'));
        expect(find.byType(ServiceStepRow), findsOneWidget);
        expect(find.text('View Service Details'), findsOneWidget);
        expect(facts, findsOneWidget);
        expect(find.text('48,250 km'), findsOneWidget);
        expect(find.text('ABC 4821'), findsOneWidget);
        expect(find.text('SO-2026-0142'), findsOneWidget);
        final factsTop = tester.getTopLeft(facts).dy;
        final stepRowTop = tester.getTopLeft(find.byType(ServiceStepRow)).dy;
        final ctaTop = tester
            .getTopLeft(find.byKey(const Key('view_service_details_button')))
            .dy;
        expect(stageBottom, lessThanOrEqualTo(factsTop));
        expect(factsTop, lessThan(updateTop));
        expect(updateTop, lessThan(ctaTop));
        expect(ctaTop, lessThan(stepRowTop));

        // Tapping primary CTA opens an honest Demo Preview sheet.
        await tester.ensureVisible(
          find.byKey(const Key('view_service_details_button')),
        );
        await tester.tap(find.byKey(const Key('view_service_details_button')));
        await tester.pumpAndSettle();
        expect(find.text('Demo Preview'), findsOneWidget);
        expect(find.text('Close Preview'), findsOneWidget);
      },
    );

    testWidgets(
      'Waiting for Parts uses same hero layout, shows No pickup estimate yet, displays reason once, and pauses progress',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          _buildScreen(
            scenario: CustomerHomeScenario.waitingForPartsUnknownEta,
          ),
        );

        expect(find.text('Demo data'), findsOneWidget);
        expect(find.text('Service paused'), findsOneWidget);
        expect(find.text('Waiting for parts'), findsOneWidget);
        expect(find.text('No pickup estimate yet'), findsNothing);
        // Waiting reason is displayed exactly once (in the hero update, not duplicated).
        expect(
          find.textContaining('front ceramic brake pad set'),
          findsOneWidget,
        );
        expect(find.byType(StudioVehicleStage), findsOneWidget);
        expect(
          find.byKey(const Key('service_ring_paused_icon')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('service_ring_paused_banner')),
          findsOneWidget,
        );
        expect(find.text('Paused — Waiting for Parts'), findsOneWidget);
        expect(find.text('Current'), findsNothing);
      },
    );

    testWidgets('Light surface text uses accessible bronze', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_buildScreen());

      final currentText = tester.widget<Text>(find.text('Current'));
      expect(currentText.style?.color, CustomerHomeAppearance.bronze);
      expect(currentText.style?.color, isNot(AutoCarePalette.champagne));
    });

    testWidgets('Cancelled order never looks completed', (tester) async {
      await tester.pumpWidget(
        _buildScreen(scenario: CustomerHomeScenario.cancelledOrder),
      );

      expect(find.text('Service cancelled'), findsOneWidget);
      expect(
        find.byKey(const Key('service_ring_cancelled_banner')),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(find.byIcon(Icons.check_circle_outline), findsNothing);
    });

    testWidgets('upcoming appointment leads with confirmed appointment', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildScreen(scenario: CustomerHomeScenario.upcomingAppointment),
      );

      expect(find.text('Confirmed Appointment'), findsOneWidget);
      expect(find.text('View Appointment'), findsOneWidget);
      expect(find.byType(VehicleVisualCard), findsOneWidget);
    });

    testWidgets('vehicle with no active service leads with Book Service', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildScreen(scenario: CustomerHomeScenario.vehicleNoService),
      );

      expect(find.text('Book Service'), findsOneWidget);
      expect(find.text('Add Vehicle'), findsNothing);
    });

    testWidgets('no vehicle shows Add Vehicle instead of Book Service', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildScreen(scenario: CustomerHomeScenario.noVehicle),
      );

      expect(find.text('Add Vehicle'), findsOneWidget);
      expect(find.text('Book Service'), findsNothing);
      expect(find.byType(VehicleVisualCard), findsNothing);
    });

    testWidgets('loading and error states render cleanly and retry recovers', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildScreen(scenario: CustomerHomeScenario.loading),
      );
      expect(
        find.byKey(const Key('customer_home_loading_card')),
        findsOneWidget,
      );

      await tester.pumpWidget(
        _buildScreen(scenario: CustomerHomeScenario.error),
      );
      expect(find.byKey(const Key('customer_home_error_card')), findsOneWidget);

      await tester.tap(find.byKey(const Key('retry_status_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('active_service_hero_card')), findsOneWidget);
    });

    testWidgets('scenario selector lives behind the demo-only control', (
      tester,
    ) async {
      await tester.pumpWidget(_buildScreen());

      expect(find.text('Demo Scenarios (Mock Data)'), findsNothing);

      await tester.tap(find.byKey(const Key('demo_controls_button')));
      await tester.pumpAndSettle();
      expect(find.text('Demo Scenarios (Mock Data)'), findsOneWidget);

      final noVehicleOption = find.byKey(
        const Key('scenario_option_noVehicle'),
      );
      await tester.ensureVisible(noVehicleOption);
      await tester.tap(noVehicleOption);
      await tester.pumpAndSettle();
      expect(find.text('Add Vehicle'), findsOneWidget);
    });

    testWidgets('unbuilt bottom navigation tabs are visibly disabled', (
      tester,
    ) async {
      await tester.pumpWidget(_buildScreen());

      final navBar = tester.widget<NavigationBar>(
        find.byKey(const Key('customer_home_bottom_nav')),
      );
      final destinations = navBar.destinations.cast<NavigationDestination>();
      expect(destinations[0].enabled, isTrue); // Home
      expect(destinations[1].enabled, isFalse); // Services
      expect(destinations[2].enabled, isFalse); // Vehicles
      expect(destinations[3].enabled, isFalse); // History
    });
  });

  group('Viewport, large text, and RTL layout checks', () {
    testWidgets(
      'In Service at 320x568 with large text scrolls cleanly without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          _buildScreen(
            scenario: CustomerHomeScenario.activeWithEta,
            textScale: 1.6,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.drag(
          find.byKey(const Key('customer_home_scroll_view')),
          const Offset(0, -320),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Waiting for Parts at 320x568 with large text scrolls cleanly without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          _buildScreen(
            scenario: CustomerHomeScenario.waitingForPartsUnknownEta,
            textScale: 1.6,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.drag(
          find.byKey(const Key('customer_home_scroll_view')),
          const Offset(0, -320),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('RTL layout at 390x844 renders without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_buildScreen(textDirection: TextDirection.rtl));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(ServiceStepRow), findsOneWidget);
      expect(find.byType(StudioVehicleStage), findsOneWidget);
    });
  });
}

import 'package:car_maintenance_app/src/components/service_progress_ring.dart';
import 'package:car_maintenance_app/src/styles/app_theme.dart';
import 'package:car_maintenance_app/src/utils/app_enums.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: AppTheme.lightTheme,
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

void main() {
  group('ServiceRingState mapping', () {
    test('waitingForParts represents a pause rather than active progress', () {
      final state = ServiceRingState.fromStatus(JobStatus.waitingForParts);
      expect(state.isPaused, isTrue);
      expect(state.isCancelled, isFalse);
      expect(state.isFullyDelivered, isFalse);
      expect(state.completedSegments, 1);
      expect(state.centerTitle, 'Paused');
      expect(state.centerSubtitle, 'Waiting for Parts');
    });

    test('cancelled has zero completed segments and never appears completed', () {
      final state = ServiceRingState.fromStatus(JobStatus.cancelled);
      expect(state.isCancelled, isTrue);
      expect(state.isPaused, isFalse);
      expect(state.isFullyDelivered, isFalse);
      expect(state.completedSegments, 0);
      expect(state.activeSegmentIndex, -1);
      expect(state.centerTitle, 'Cancelled');
      expect(state.centerSubtitle, 'Not completed');
    });

    test('normal lifecycle stages advance honestly across 4 stages', () {
      expect(ServiceRingState.fromStatus(JobStatus.pending).completedSegments, 1);
      expect(ServiceRingState.fromStatus(JobStatus.inService).completedSegments, 2);
      expect(ServiceRingState.fromStatus(JobStatus.completed).completedSegments, 3);
      final delivered = ServiceRingState.fromStatus(JobStatus.delivered);
      expect(delivered.completedSegments, 4);
      expect(delivered.isFullyDelivered, isTrue);
    });
  });

  group('ServiceStepRow widget', () {
    testWidgets('waitingForParts renders paused indicator and pause banner', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const ServiceStepRow(
            status: JobStatus.waitingForParts,
            detailNote: 'Front brake pads backordered',
          ),
        ),
      );

      expect(find.byKey(const Key('service_ring_paused_icon')), findsOneWidget);
      expect(find.byKey(const Key('service_ring_paused_banner')), findsOneWidget);
      expect(find.byIcon(Icons.pause_circle_filled), findsOneWidget);
      expect(find.text('Paused'), findsOneWidget);
      expect(find.textContaining('Front brake pads backordered'), findsOneWidget);
      // Must not show active "Current" forward-progress label when paused.
      expect(find.text('Current'), findsNothing);
      expect(find.textContaining('(Current)'), findsNothing);
    });

    testWidgets('cancelled renders cancelled state and never looks completed', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const ServiceStepRow(
            status: JobStatus.cancelled,
            detailNote: 'Customer declined estimate',
          ),
        ),
      );

      expect(
        find.byKey(const Key('service_ring_cancelled_icon')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('service_ring_cancelled_banner')),
        findsOneWidget,
      );
      expect(find.textContaining('Cancelled (not completed)'), findsOneWidget);
      expect(find.textContaining('Customer declined estimate'), findsOneWidget);
      // Cancelled must never show any completed checkmarks or delivered icon.
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(find.byIcon(Icons.check_circle_outline), findsNothing);
      expect(
        find.byKey(const Key('service_ring_delivered_icon')),
        findsNothing,
      );
    });

    testWidgets(
      'inService renders current step label without pause or cancel banners',
      (tester) async {
        await tester.pumpWidget(
          _wrap(const ServiceStepRow(status: JobStatus.inService)),
        );

        expect(find.text('Pending'), findsOneWidget);
        expect(find.text('In Service'), findsOneWidget);
        expect(find.text('Current'), findsOneWidget);
        expect(find.byKey(const Key('service_ring_paused_banner')), findsNothing);
        expect(
          find.byKey(const Key('service_ring_cancelled_banner')),
          findsNothing,
        );
      },
    );
  });
}

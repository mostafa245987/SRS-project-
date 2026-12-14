import 'dart:convert';
import 'dart:math' as math;

import 'package:car_maintenance_app/src/app/customer_home_screen.dart';
import 'package:car_maintenance_app/src/app/service_details_screen.dart';
import 'package:car_maintenance_app/src/storage/api_config.dart';
import 'package:car_maintenance_app/src/storage/auth_repository.dart';
import 'package:car_maintenance_app/src/storage/service_order_repository.dart';
import 'package:car_maintenance_app/src/styles/app_theme.dart';
import 'package:car_maintenance_app/src/utils/app_enums.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _custSession = AuthSession(
  token: 'polish-token',
  userId: 50,
  username: 'customer_polish',
  role: UserRole.customer,
  fullName: 'Polish Customer',
);

double _srgbChannelToLinear(double c) {
  return c <= 0.03928
      ? c / 12.92
      : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
}

double _relativeLuminance(Color color) {
  final r = _srgbChannelToLinear(color.r);
  final g = _srgbChannelToLinear(color.g);
  final b = _srgbChannelToLinear(color.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

Color _compositeOver(Color fg, Color bg) {
  final a = fg.a;
  return Color.from(
    alpha: 1.0,
    red: fg.r * a + bg.r * (1.0 - a),
    green: fg.g * a + bg.g * (1.0 - a),
    blue: fg.b * a + bg.b * (1.0 - a),
  );
}

double _contrastRatio(Color fg, Color bg) {
  final l1 = _relativeLuminance(fg);
  final l2 = _relativeLuminance(bg);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

ServiceOrderRepository _mockRepo({
  required String status,
  required String orderNumber,
  required String statusSummary,
  String? estimatedCompletion,
  String? waitingReasonLabel,
  String? cancellationReason,
  Map<String, dynamic>? estimate,
  Map<String, dynamic>? invoice,
}) {
  final client = MockClient((request) async {
    final path = request.url.path;
    if (path == '/api/v1/customer/home') {
      return http.Response(
        jsonEncode({
          'vehicle': {
            'vehicleId': 80,
            'plateNumber': 'ABC 4821',
            'make': 'Toyota',
            'model': 'Corolla',
            'modelYear': 2022,
            'currentOdometerKm': 41200,
          },
          'activeOrder': {
            'serviceOrderId': 501,
            'orderNumber': orderNumber,
            'status': status,
            'estimatedCompletion': estimatedCompletion,
            'statusSummary': statusSummary,
            'waitingReasonLabel': waitingReasonLabel,
            'cancellationReason': cancellationReason,
          },
          'upcomingAppointment': null,
        }),
        200,
      );
    }
    if (path == '/api/v1/service-orders/501/details') {
      return http.Response(
        jsonEncode({
          'order': {
            'serviceOrderId': 501,
            'orderNumber': orderNumber,
            'status': status,
            'statusSummary': statusSummary,
            'estimatedCompletion': estimatedCompletion,
            'waitingReasonLabel': waitingReasonLabel,
            'cancellationReason': cancellationReason,
            'vehicle': {
              'vehicleId': 80,
              'plateNumber': 'ABC 4821',
              'make': 'Toyota',
              'model': 'Corolla',
              'modelYear': 2022,
              'currentOdometerKm': 41200,
            },
          },
          'estimate': estimate,
        }),
        200,
      );
    }
    if (path == '/api/v1/service-orders/501/invoice') {
      if (invoice == null) {
        return http.Response(
          jsonEncode({'error': 'Not found', 'code': 'INVOICE_NOT_FOUND'}),
          404,
        );
      }
      return http.Response(jsonEncode({'invoice': invoice}), 200);
    }
    return http.Response('{}', 404);
  });

  return ServiceOrderRepository(
    baseUrl: 'http://127.0.0.1:3000',
    client: client,
  );
}

Map<String, dynamic> _sampleQuote({bool approved = false}) => {
  'revisionId': 1,
  'versionNumber': 1,
  'versionHash': 'hash_polish_v1',
  'currency': 'EGP',
  'servicesSubtotalCents': 75000,
  'partsSubtotalCents': 50000,
  'totalCents': 125000,
  'servicesSubtotal': '750.00',
  'partsSubtotal': '500.00',
  'total': '1250.00',
  'customerNotes': 'Includes OEM filter.',
  'createdAt': '2026-12-12T12:00:00.000Z',
  'items': [
    {
      'lineType': 'SERVICE',
      'serviceTypeId': 1,
      'description': '40,000 km Periodic Service',
      'quantity': '1.00',
      'unitPriceCents': 75000,
      'unitPrice': '750.00',
      'lineTotalCents': 75000,
      'lineTotal': '750.00',
    },
  ],
  'currentDecision': approved
      ? {
          'decisionId': 1,
          'revisionId': 1,
          'versionNumber': 1,
          'decision': 'APPROVED',
          'decidedByRole': 'CUSTOMER',
          'decidedAt': '2026-12-12T12:05:00.000Z',
        }
      : null,
  'decisionHistory': [],
};

Map<String, dynamic> _sampleInvoice({String orderStatus = 'DELIVERED'}) => {
  'invoiceId': 6,
  'invoiceNumber': 'INV-2026-0404',
  'serviceOrderId': 501,
  'orderNumber': 'SO-2026-0404',
  'orderStatus': orderStatus,
  'currency': 'EGP',
  'issuedAt': '2026-12-12T18:00:00.000Z',
  'servicesTotal': '750.00',
  'partsTotal': '500.00',
  'discount': '0.00',
  'totalAmount': '1250.00',
  'amountPaid': '1250.00',
  'remainingBalance': '0.00',
  'paymentStatus': 'PAID',
  'paidAt': '2026-12-12T18:05:00.000Z',
  'noPaymentDue': false,
  'deliveredAt': orderStatus == 'DELIVERED' ? '2026-12-12T18:10:00.000Z' : null,
  'deliveredTo': orderStatus == 'DELIVERED' ? 'Heba El-Masry' : null,
  'lines': [
    {
      'lineType': 'SERVICE',
      'description': '40,000 km Periodic Service',
      'quantity': '1.00',
      'unitPrice': '750.00',
      'lineTotal': '750.00',
    },
  ],
  'payments': [],
};

void main() {
  group('WCAG AA Composited Contrast Verification', () {
    test('all rendered customer UI color pairs pass WCAG AA & Safeguard 1 amber >= 6.5:1', () {
      final pillOverTop = _compositeOver(
        AppTheme.heroPillSurface,
        AppTheme.heroNavyTop,
      );
      final spotlightOverMid = _compositeOver(
        AppTheme.electricBlue.withValues(alpha: 0.13),
        AppTheme.navy,
      );

      // Hero text & translucent pill on actual composited surfaces
      expect(
        _contrastRatio(AppTheme.onNavyPrimary, AppTheme.heroNavyTop),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppTheme.onNavyPrimary, spotlightOverMid),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppTheme.onNavyPrimary, pillOverTop),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppTheme.onNavySecondary, AppTheme.heroNavyTop),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppTheme.onNavyMuted, AppTheme.heroNavyTop),
        greaterThanOrEqualTo(4.5),
      );

      // Status dots on translucent hero pill (>= 3.0:1 UI contrast)
      for (final dot in [
        AppTheme.statusDotInService,
        AppTheme.statusDotWaiting,
        AppTheme.statusDotCompleted,
        AppTheme.statusDotDelivered,
        AppTheme.statusDotCancelled,
        AppTheme.statusDotPending,
      ]) {
        expect(_contrastRatio(dot, pillOverTop), greaterThanOrEqualTo(3.0));
      }

      // Safeguard 1: Amber light pill (#8A3B0C on #FEF3C7) >= 6.5:1
      final amberRatio = _contrastRatio(
        AppTheme.pillAmberFg,
        AppTheme.pillAmberBg,
      );
      expect(amberRatio, greaterThanOrEqualTo(6.5));

      // Other semantic light pills (>= 4.5:1)
      expect(
        _contrastRatio(AppTheme.pillInServiceFg, AppTheme.pillInServiceBg),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppTheme.pillEmeraldFg, AppTheme.pillEmeraldBg),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppTheme.pillDeliveredFg, AppTheme.pillDeliveredBg),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppTheme.pillCancelledFg, AppTheme.pillCancelledBg),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppTheme.bodyText, AppTheme.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppTheme.mutedText, AppTheme.surface),
        greaterThanOrEqualTo(4.5),
      );
    });
  });

  group('State-Aware Navy Hero (Safeguards 2 & 3)', () {
    testWidgets(
      'WAITING_FOR_PARTS shows Service paused / Waiting for parts, single reason, zero ETA placeholder, and zero animation',
      (tester) async {
        final repo = _mockRepo(
          status: 'WAITING_FOR_PARTS',
          orderNumber: 'SO-2026-0002',
          statusSummary:
              'Waiting on front ceramic brake pad set (out of stock).',
          waitingReasonLabel: 'Front ceramic brake pad set (out of stock)',
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: CustomerHomeScreen(
              mode: AppMode.live,
              session: _custSession,
              sessionGeneration: 1,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Service paused'), findsOneWidget);
        expect(find.text('Waiting for parts'), findsOneWidget);
        expect(find.text('No pickup estimate yet'), findsNothing);
        expect(find.text('Estimated pickup'), findsNothing);
        // Safeguard 3: waiting reason appears strictly once
        expect(
          find.textContaining('front ceramic brake pad set'),
          findsOneWidget,
        );
        // Strictly static hero arc (no AnimationController / TickerMode active)
        expect(find.byKey(const Key('dashboard_service_dial')), findsOneWidget);
        expect(tester.binding.hasScheduledFrame, isFalse);
      },
    );

    testWidgets(
      'COMPLETED shows Service complete / Ready for pickup with zero ETA placeholder',
      (tester) async {
        final repo = _mockRepo(
          status: 'COMPLETED',
          orderNumber: 'SO-2026-0223',
          statusSummary:
              'Service is complete and your vehicle is ready for pickup.',
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: CustomerHomeScreen(
              mode: AppMode.live,
              session: _custSession,
              sessionGeneration: 1,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Service complete'), findsOneWidget);
        expect(find.text('Ready for pickup'), findsOneWidget);
        expect(find.text('No pickup estimate yet'), findsNothing);
        expect(find.text('Estimated pickup'), findsNothing);
      },
    );

    testWidgets(
      'DELIVERED shows Handover complete / Vehicle delivered with zero ETA placeholder',
      (tester) async {
        final repo = _mockRepo(
          status: 'DELIVERED',
          orderNumber: 'SO-2026-0404',
          statusSummary: 'Your vehicle has been delivered.',
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: CustomerHomeScreen(
              mode: AppMode.live,
              session: _custSession,
              sessionGeneration: 1,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Handover complete'), findsOneWidget);
        expect(find.text('Vehicle delivered'), findsOneWidget);
        expect(find.text('No pickup estimate yet'), findsNothing);
        expect(find.text('Estimated pickup'), findsNothing);
      },
    );
  });

  group('ServiceDetailsScreen Priority Ordering & Quiet Accents', () {
    testWidgets(
      'Pending Approval places amber-accented quote & Approve/Decline ABOVE order summary',
      (tester) async {
        final repo = _mockRepo(
          status: 'PENDING',
          orderNumber: 'SO-2026-0501',
          statusSummary: 'Your vehicle is checked in and queued for service.',
          estimate: _sampleQuote(approved: false),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: ServiceDetailsScreen(
              serviceOrderId: 501,
              session: _custSession,
              sessionGeneration: 1,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('estimate_priority_amber_strip')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('approve_estimate_button')),
          findsOneWidget,
        );

        final quoteTop = tester
            .getTopLeft(find.byKey(const Key('details_estimate_card')))
            .dy;
        final summaryTop = tester
            .getTopLeft(find.byKey(const Key('details_service_summary_card')))
            .dy;
        expect(quoteTop, lessThan(summaryTop));
      },
    );

    testWidgets(
      'Delivered with Final Invoice places emerald-accented Final Invoice ABOVE quiet Historical Quote',
      (tester) async {
        final repo = _mockRepo(
          status: 'DELIVERED',
          orderNumber: 'SO-2026-0404',
          statusSummary: 'Your vehicle has been delivered.',
          estimate: _sampleQuote(approved: true),
          invoice: _sampleInvoice(orderStatus: 'DELIVERED'),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: ServiceDetailsScreen(
              serviceOrderId: 501,
              session: _custSession,
              sessionGeneration: 1,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('invoice_priority_strip')), findsOneWidget);
        expect(
          find.byKey(const Key('estimate_priority_amber_strip')),
          findsNothing,
        );
        expect(find.text('Historical Quote (v1)'), findsOneWidget);
        expect(find.text('No pickup estimate yet'), findsNothing);
        expect(find.text('Vehicle delivered'), findsOneWidget);

        final invoiceTop = tester
            .getTopLeft(find.byKey(const Key('customer_invoice_card')))
            .dy;
        final historicalQuoteTop = tester
            .getTopLeft(find.byKey(const Key('details_estimate_card')))
            .dy;
        expect(invoiceTop, lessThan(historicalQuoteTop));
      },
    );

    for (final finishedStatus in ['COMPLETED', 'DELIVERED', 'CANCELLED']) {
      testWidgets(
        'Finished order ($finishedStatus) with no estimate NEVER shows "No estimate prepared yet" or ETA placeholder',
        (tester) async {
          final repo = _mockRepo(
            status: finishedStatus,
            orderNumber: 'SO-2026-0404',
            statusSummary: 'Finished status summary.',
            estimate: null,
            invoice: finishedStatus == 'CANCELLED'
                ? null
                : _sampleInvoice(orderStatus: finishedStatus),
          );
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: ServiceDetailsScreen(
                serviceOrderId: 501,
                session: _custSession,
                sessionGeneration: 1,
                repository: repo,
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('No estimate prepared yet'), findsNothing);
          expect(
            find.byKey(const Key('details_no_estimate_text')),
            findsNothing,
          );
          expect(find.text('No pickup estimate yet'), findsNothing);
        },
      );
    }
  });

  group('Responsive 320x568 + 1.6x + RTL Matrix (Zero Overflow)', () {
    for (final textScale in [1.0, 1.6]) {
      for (final dir in [TextDirection.ltr, TextDirection.rtl]) {
        testWidgets(
          'Waiting for Parts, Pending Approval, and Delivered render without overflow at 320x568 scale=$textScale dir=${dir.name}',
          (tester) async {
            tester.view.physicalSize = const Size(320, 568);
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.reset);

            // 1. Waiting for Parts Home
            await tester.pumpWidget(
              MaterialApp(
                theme: AppTheme.lightTheme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(textScale)),
                  child: Directionality(textDirection: dir, child: child!),
                ),
                home: CustomerHomeScreen(
                  mode: AppMode.live,
                  session: _custSession,
                  sessionGeneration: 1,
                  repository: _mockRepo(
                    status: 'WAITING_FOR_PARTS',
                    orderNumber: 'SO-2026-0002',
                    statusSummary: 'Waiting on front ceramic brake pad set (out of stock).',
                    waitingReasonLabel:
                        'Front ceramic brake pad set (out of stock)',
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);

            // 2. Pending Approval ServiceDetailsScreen
            await tester.pumpWidget(
              MaterialApp(
                theme: AppTheme.lightTheme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(textScale)),
                  child: Directionality(textDirection: dir, child: child!),
                ),
                home: ServiceDetailsScreen(
                  serviceOrderId: 501,
                  session: _custSession,
                  sessionGeneration: 1,
                  repository: _mockRepo(
                    status: 'PENDING',
                    orderNumber: 'SO-2026-0501',
                    statusSummary: 'Checked in.',
                    estimate: _sampleQuote(approved: false),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);

            // 3. Delivered ServiceDetailsScreen with Final Invoice + Historical Quote
            await tester.pumpWidget(
              MaterialApp(
                theme: AppTheme.lightTheme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(textScale)),
                  child: Directionality(textDirection: dir, child: child!),
                ),
                home: ServiceDetailsScreen(
                  serviceOrderId: 501,
                  session: _custSession,
                  sessionGeneration: 1,
                  repository: _mockRepo(
                    status: 'DELIVERED',
                    orderNumber: 'SO-2026-0404',
                    statusSummary: 'Your vehicle has been delivered.',
                    estimate: _sampleQuote(approved: true),
                    invoice: _sampleInvoice(orderStatus: 'DELIVERED'),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });
}

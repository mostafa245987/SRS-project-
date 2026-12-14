import 'dart:async';
import 'dart:convert';
import 'package:car_maintenance_app/src/app/advisor_estimate_screen.dart';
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

Map<String, dynamic> _sampleDetailsJson({
  int serviceOrderId = 42,
  String orderNumber = 'SO-2026-0042',
  String status = 'PENDING',
  String? estimatedCompletion = '2026-12-15T15:00:00.000Z',
  Map<String, dynamic>? estimate,
}) {
  return {
    'order': {
      'serviceOrderId': serviceOrderId,
      'orderNumber': orderNumber,
      'status': status,
      'statusSummary': 'Order summary for testing.',
      'estimatedCompletion': estimatedCompletion,
      'waitingReasonLabel': status == 'WAITING_FOR_PARTS'
          ? 'Waiting for genuine brake pads.'
          : null,
      'cancellationReason': status == 'CANCELLED' ? 'Customer cancelled.' : null,
      'vehicle': {
        'vehicleId': 9,
        'plateNumber': 'EGP 5520',
        'make': 'Mazda',
        'model': '3',
        'modelYear': 2022,
        'currentOdometerKm': 24100,
      },
    },
    'estimate': estimate,
  };
}

Map<String, dynamic> _sampleEstimateJson({
  int versionNumber = 1,
  String versionHash = 'hash_v1_abc',
  int servicesSubtotalCents = 75000,
  int partsSubtotalCents = 80000,
  int totalCents = 155000,
  String total = '1550.00',
  String servicesSubtotal = '750.00',
  String partsSubtotal = '800.00',
  String? customerNotes = 'Includes 12-month warranty.',
  Map<String, dynamic>? currentDecision,
}) {
  return {
    'revisionId': versionNumber,
    'versionNumber': versionNumber,
    'versionHash': versionHash,
    'currency': 'EGP',
    'servicesSubtotalCents': servicesSubtotalCents,
    'partsSubtotalCents': partsSubtotalCents,
    'totalCents': totalCents,
    'servicesSubtotal': servicesSubtotal,
    'partsSubtotal': partsSubtotal,
    'total': total,
    'customerNotes': customerNotes,
    'createdAt': '2026-12-12T12:00:00.000Z',
    'items': [
      {
        'lineType': 'SERVICE',
        'serviceTypeId': 1,
        'description': 'Oil & Filter Change',
        'quantity': '1',
        'unitPriceCents': servicesSubtotalCents,
        'unitPrice': servicesSubtotal,
        'lineTotalCents': servicesSubtotalCents,
        'lineTotal': servicesSubtotal,
      },
      {
        'lineType': 'PART',
        'serviceTypeId': null,
        'description': 'Synthetic Oil 5W-30',
        'quantity': '1',
        'unitPriceCents': partsSubtotalCents,
        'unitPrice': partsSubtotal,
        'lineTotalCents': partsSubtotalCents,
        'lineTotal': partsSubtotal,
      },
    ],
    'currentDecision': currentDecision,
    'decisionHistory': currentDecision == null ? [] : [currentDecision],
  };
}

Map<String, dynamic> _sampleDecisionJson(String decision, {int versionNumber = 1}) {
  return {
    'decisionId': 100 + versionNumber,
    'revisionId': versionNumber,
    'versionNumber': versionNumber,
    'decision': decision,
    'decidedByRole': 'CUSTOMER',
    'decisionNote': null,
    'decidedAt': '2026-12-12T12:05:00.000Z',
  };
}

const _customerSession = AuthSession(
  token: 'cust-token',
  userId: 8,
  username: 'customerE',
  role: UserRole.customer,
  fullName: 'Test Customer E',
);

const _advisorSession = AuthSession(
  token: 'adv-token',
  userId: 1,
  username: 'advisor1',
  role: UserRole.serviceAdvisor,
  fullName: 'Sara Advisor',
);

void main() {
  group('Phase 2B Customer ServiceDetailsScreen', () {
    testWidgets('shows clear empty state when no estimate has been prepared yet', (
      tester,
    ) async {
      final client = MockClient((request) async {
        expect(request.url.path, '/api/v1/service-orders/42/details');
        return http.Response(jsonEncode(_sampleDetailsJson(estimate: null)), 200);
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: ServiceDetailsScreen(
            serviceOrderId: 42,
            session: _customerSession,
            sessionGeneration: 1,
            repository: ServiceOrderRepository(
              client: client,
              baseUrl: 'http://127.0.0.1:3000',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('details_no_estimate_text')), findsOneWidget);
      expect(find.text('No estimate prepared yet'), findsOneWidget);
      expect(find.byKey(const Key('approve_estimate_button')), findsNothing);
      expect(find.byKey(const Key('decline_estimate_button')), findsNothing);
    });

    testWidgets('approving pending estimate sends version/hash and updates UI while staying Pending', (
      tester,
    ) async {
      Map<String, dynamic>? sentBody;
      final client = MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode(_sampleDetailsJson(estimate: _sampleEstimateJson())),
            200,
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/service-orders/42/estimate/decision') {
          sentBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'serviceOrderId': 42,
              'status': 'PENDING',
              'estimate': _sampleEstimateJson(
                currentDecision: _sampleDecisionJson('APPROVED'),
              ),
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'error': 'Unexpected'}), 500);
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: ServiceDetailsScreen(
            serviceOrderId: 42,
            session: _customerSession,
            sessionGeneration: 1,
            repository: ServiceOrderRepository(
              client: client,
              baseUrl: 'http://127.0.0.1:3000',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pending Review'), findsOneWidget);
      expect(find.text('EGP 1,550.00'), findsOneWidget);
      expect(find.byKey(const Key('approve_estimate_button')), findsOneWidget);
      expect(find.byKey(const Key('decline_estimate_button')), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('approve_estimate_button')));
      await tester.tap(find.byKey(const Key('approve_estimate_button')));
      await tester.pumpAndSettle();

      expect(sentBody?['versionNumber'], 1);
      expect(sentBody?['versionHash'], 'hash_v1_abc');
      expect(sentBody?['decision'], 'APPROVED');
      expect(find.text('Approved'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.byKey(const Key('approve_estimate_button')), findsNothing);
      expect(find.byKey(const Key('decline_estimate_button')), findsNothing);
    });

    testWidgets('declining pending estimate updates pill to Declined while staying Pending', (
      tester,
    ) async {
      final client = MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode(_sampleDetailsJson(estimate: _sampleEstimateJson())),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'serviceOrderId': 42,
            'status': 'PENDING',
            'estimate': _sampleEstimateJson(
              currentDecision: _sampleDecisionJson('DECLINED'),
            ),
          }),
          200,
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: ServiceDetailsScreen(
            serviceOrderId: 42,
            session: _customerSession,
            sessionGeneration: 1,
            repository: ServiceOrderRepository(
              client: client,
              baseUrl: 'http://127.0.0.1:3000',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('decline_estimate_button')));
      await tester.tap(find.byKey(const Key('decline_estimate_button')));
      await tester.pumpAndSettle();

      expect(find.text('Declined'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.byKey(const Key('approve_estimate_button')), findsNothing);
    });

    for (final nonPendingStatus in [
      'IN_SERVICE',
      'WAITING_FOR_PARTS',
      'CANCELLED',
    ]) {
      testWidgets('hides Approve/Decline buttons for non-PENDING status ($nonPendingStatus)', (
        tester,
      ) async {
        final client = MockClient((_) async {
          return http.Response(
            jsonEncode(
              _sampleDetailsJson(
                status: nonPendingStatus,
                estimate: _sampleEstimateJson(currentDecision: null),
              ),
            ),
            200,
          );
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: ServiceDetailsScreen(
              serviceOrderId: 42,
              session: _customerSession,
              sessionGeneration: 1,
              repository: ServiceOrderRepository(
                client: client,
                baseUrl: 'http://127.0.0.1:3000',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('details_estimate_card')), findsOneWidget);
        expect(find.byKey(const Key('approve_estimate_button')), findsNothing);
        expect(find.byKey(const Key('decline_estimate_button')), findsNothing);
      });
    }

    testWidgets('stale 409 STALE_ESTIMATE reloads v2 cleanly without auto-submitting', (
      tester,
    ) async {
      var getCalls = 0;
      var postCalls = 0;

      final client = MockClient((request) async {
        if (request.method == 'GET') {
          getCalls++;
          if (getCalls == 1) {
            return http.Response(
              jsonEncode(_sampleDetailsJson(estimate: _sampleEstimateJson())),
              200,
            );
          }
          return http.Response(
            jsonEncode(
              _sampleDetailsJson(
                estimate: _sampleEstimateJson(
                  versionNumber: 2,
                  versionHash: 'hash_v2_xyz',
                  total: '1850.00',
                  partsSubtotal: '1100.00',
                ),
              ),
            ),
            200,
          );
        }
        if (request.method == 'POST') {
          postCalls++;
          return http.Response(
            jsonEncode({
              'code': 'STALE_ESTIMATE',
              'error': 'Estimate has changed.',
            }),
            409,
          );
        }
        return http.Response(jsonEncode({'error': 'Unexpected'}), 500);
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: ServiceDetailsScreen(
            serviceOrderId: 42,
            session: _customerSession,
            sessionGeneration: 1,
            repository: ServiceOrderRepository(
              client: client,
              baseUrl: 'http://127.0.0.1:3000',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('approve_estimate_button')));
      await tester.tap(find.byKey(const Key('approve_estimate_button')));
      await tester.pumpAndSettle();

      expect(postCalls, 1, reason: 'Must NOT auto-resubmit decision on 409');
      expect(getCalls, 2, reason: 'Must reload latest estimate after 409');
      expect(find.byKey(const Key('details_stale_notice')), findsOneWidget);
      expect(find.text('Price Estimate (v2)'), findsOneWidget);
      expect(find.text('EGP 1,850.00'), findsOneWidget);
      expect(find.byKey(const Key('approve_estimate_button')), findsOneWidget);
    });

    testWidgets('scrolls cleanly at 320x568 with 1.6x text scale and supports RTL without overflow', (
      tester,
    ) async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode(_sampleDetailsJson(estimate: _sampleEstimateJson())),
          200,
        );
      });

      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 568),
              textScaler: TextScaler.linear(1.6),
            ),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: ServiceDetailsScreen(
                serviceOrderId: 42,
                session: _customerSession,
                sessionGeneration: 1,
                repository: ServiceOrderRepository(
                  client: client,
                  baseUrl: 'http://127.0.0.1:3000',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('service_details_scroll_view')), findsOneWidget);
      await tester.drag(
        find.byKey(const Key('service_details_scroll_view')),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('Phase 2B AdvisorEstimateScreen', () {
    testWidgets('adds service & part lines, shows reset warning for decided estimate, and handles 409 reload', (
      tester,
    ) async {
      var detailsCalls = 0;
      var putCalls = 0;
      Map<String, dynamic>? lastPutBody;

      final client = MockClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/api/v1/advisor/service-types') {
          return http.Response(
            jsonEncode({
              'currency': 'EGP',
              'serviceTypes': [
                {
                  'serviceTypeId': 1,
                  'name': 'Oil & Filter Change',
                  'description': 'Full synthetic oil and filter',
                  'standardPriceCents': 75000,
                  'standardPrice': '750.00',
                },
              ],
            }),
            200,
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/api/v1/service-orders/42/details') {
          detailsCalls++;
          return http.Response(
            jsonEncode(
              _sampleDetailsJson(
                estimate: _sampleEstimateJson(
                  versionNumber: detailsCalls == 1 ? 1 : 2,
                  versionHash: detailsCalls == 1 ? 'hash_v1' : 'hash_v2',
                  currentDecision: detailsCalls == 1
                      ? _sampleDecisionJson('APPROVED')
                      : null,
                ),
              ),
            ),
            200,
          );
        }
        if (request.method == 'PUT' &&
            request.url.path == '/api/v1/service-orders/42/estimate') {
          putCalls++;
          lastPutBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'code': 'STALE_ESTIMATE',
              'error': 'Estimate changed on server.',
            }),
            409,
          );
        }
        return http.Response(jsonEncode({'error': 'Unexpected'}), 500);
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AdvisorEstimateScreen(
            serviceOrderId: 42,
            orderNumber: 'SO-2026-0042',
            session: _advisorSession,
            sessionGeneration: 1,
            repository: ServiceOrderRepository(
              client: client,
              baseUrl: 'http://127.0.0.1:3000',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Amber warning banner shown because v1 was already approved.
      expect(
        find.byKey(const Key('advisor_reset_decision_warning')),
        findsOneWidget,
      );

      // Add a part line and publish; server returns 409 STALE_ESTIMATE.
      await tester.enterText(
        find.byKey(const Key('part_desc_field')),
        'Air Filter',
      );
      await tester.enterText(find.byKey(const Key('part_price_field')), '250.00');
      await tester.ensureVisible(find.byKey(const Key('add_part_line_button')));
      await tester.tap(find.byKey(const Key('add_part_line_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('publish_estimate_button')));
      await tester.tap(find.byKey(const Key('publish_estimate_button')));
      await tester.pumpAndSettle();

      expect(putCalls, 1, reason: 'Must NOT auto-resubmit on 409');
      expect(lastPutBody?['expectedVersionNumber'], 1);
      expect(lastPutBody?['expectedVersionHash'], 'hash_v1');
      expect(detailsCalls, 2, reason: 'Must reload latest estimate after 409');
      expect(find.byKey(const Key('advisor_estimate_banner')), findsOneWidget);
    });
  });

  group('Phase 2B Session Isolation & Demo Mode Separation', () {
    testWidgets('discards in-flight stale DATA response after account switch / sessionGeneration bump', (
      tester,
    ) async {
      final completer = Completer<http.Response>();
      var activeGeneration = 1;
      var activeUserId = 8;

      final client = MockClient((_) => completer.future);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: ServiceDetailsScreen(
            serviceOrderId: 42,
            session: _customerSession,
            sessionGeneration: 1,
            isSessionActive: (gen, uid) =>
                gen == activeGeneration && uid == activeUserId,
            repository: ServiceOrderRepository(
              client: client,
              baseUrl: 'http://127.0.0.1:3000',
            ),
          ),
        ),
      );
      await tester.pump();

      // Simulate logout / account switch BEFORE the in-flight response returns.
      activeGeneration = 2;
      activeUserId = 99;

      // Late 200 OK response arrives from old session.
      completer.complete(
        http.Response(
          jsonEncode(_sampleDetailsJson(orderNumber: 'SO-LEAK-9999')),
          200,
        ),
      );
      await tester.pump();

      expect(find.text('SO-LEAK-9999'), findsNothing);
      expect(find.byKey(const Key('details_service_summary_card')), findsNothing);
    });

    testWidgets('discards in-flight stale ERROR response after account switch / sessionGeneration bump', (
      tester,
    ) async {
      final completer = Completer<http.Response>();
      var activeGeneration = 1;
      var activeUserId = 8;

      final client = MockClient((_) => completer.future);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: ServiceDetailsScreen(
            serviceOrderId: 42,
            session: _customerSession,
            sessionGeneration: 1,
            isSessionActive: (gen, uid) =>
                gen == activeGeneration && uid == activeUserId,
            repository: ServiceOrderRepository(
              client: client,
              baseUrl: 'http://127.0.0.1:3000',
            ),
          ),
        ),
      );
      await tester.pump();

      // Simulate logout / account switch BEFORE the in-flight error arrives.
      activeGeneration = 2;
      activeUserId = 99;

      // Late 500 error arrives from old session.
      completer.complete(
        http.Response(jsonEncode({'error': 'Stale session boom'}), 500),
      );
      await tester.pump();

      expect(find.byKey(const Key('details_error_card')), findsNothing);
      expect(find.text('Stale session boom'), findsNothing);
    });

    testWidgets('Demo Mode View Service Details still opens Demo Preview sheet instead of live API screen', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const CustomerHomeScreen(mode: AppMode.demo),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('view_service_details_button')),
      );
      await tester.tap(find.byKey(const Key('view_service_details_button')));
      await tester.pumpAndSettle();

      expect(find.text('Demo Preview'), findsOneWidget);
      expect(find.byKey(const Key('service_details_scroll_view')), findsNothing);
    });

    testWidgets('AdvisorEstimateScreen surfaces LEGACY_ITEM_RESOLUTION_BLOCKED cleanly and disables Publish without crashing', (
      tester,
    ) async {
      var putCalls = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/api/v1/advisor/service-types') {
          return http.Response(
            jsonEncode({'currency': 'EGP', 'serviceTypes': []}),
            200,
          );
        }
        if (request.url.path == '/api/v1/service-orders/42/details') {
          final est = _sampleEstimateJson();
          est['editable'] = false;
          est['editBlockedCode'] = 'LEGACY_ITEM_RESOLUTION_BLOCKED';
          est['editBlockedReason'] =
              'Cannot safely edit this legacy estimate because an existing service line matches multiple order items ambiguously.';
          return http.Response(
            jsonEncode(_sampleDetailsJson(estimate: est)),
            200,
          );
        }
        if (request.method == 'PUT') {
          putCalls++;
        }
        return http.Response(jsonEncode({'error': 'Unexpected'}), 500);
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AdvisorEstimateScreen(
            serviceOrderId: 42,
            orderNumber: 'SO-2026-0042',
            session: _advisorSession,
            sessionGeneration: 1,
            repository: ServiceOrderRepository(
              client: client,
              baseUrl: 'http://127.0.0.1:3000',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('advisor_edit_blocked_banner')), findsOneWidget);
      final publishBtn = tester.widget<FilledButton>(
        find.byKey(const Key('publish_estimate_button')),
      );
      expect(publishBtn.onPressed, isNull);
      expect(putCalls, 0);
    });
  });
}

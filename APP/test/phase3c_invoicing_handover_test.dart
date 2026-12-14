import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:car_maintenance_app/src/app/advisor_invoice_handover_screen.dart';
import 'package:car_maintenance_app/src/app/customer_home_screen.dart';
import 'package:car_maintenance_app/src/storage/api_config.dart';
import 'package:car_maintenance_app/src/storage/auth_repository.dart';
import 'package:car_maintenance_app/src/storage/service_order_repository.dart';
import 'package:car_maintenance_app/src/styles/app_theme.dart';
import 'package:car_maintenance_app/src/utils/app_enums.dart';

AuthSession _advisorSession() => const AuthSession(
      token: 'adv-token',
      userId: 1,
      username: 'advisor1',
      role: UserRole.serviceAdvisor,
      fullName: 'Sara Advisor',
    );

AuthSession _customerSession() => const AuthSession(
      token: 'cust-token',
      userId: 50,
      username: 'customerH',
      role: UserRole.customer,
      fullName: 'Heba Customer',
    );

Map<String, dynamic> _invoiceJson({
  required String paymentStatus,
  required String orderStatus,
  String totalAmount = '1120.00',
  String amountPaid = '0.00',
  String remainingBalance = '1120.00',
  bool noPaymentDue = false,
  String? deliveredTo,
  List<Map<String, dynamic>> payments = const [],
}) {
  return {
    'invoice': {
      'invoiceId': 99,
      'invoiceNumber': 'INV-2026-0300',
      'serviceOrderId': 300,
      'orderNumber': 'SO-2026-0300',
      'orderStatus': orderStatus,
      'currency': 'EGP',
      'issuedAt': '2026-12-12T18:00:00.000Z',
      'servicesTotal': noPaymentDue ? '0.00' : '600.00',
      'partsTotal': noPaymentDue ? '0.00' : '520.00',
      'discount': '0.00',
      'totalAmount': totalAmount,
      'amountPaid': amountPaid,
      'remainingBalance': remainingBalance,
      'paymentStatus': paymentStatus,
      'paidAt': paymentStatus == 'PAID' && !noPaymentDue
          ? '2026-12-12T18:05:00.000Z'
          : null,
      'noPaymentDue': noPaymentDue,
      'deliveredAt': orderStatus == 'DELIVERED'
          ? '2026-12-12T18:10:00.000Z'
          : null,
      'deliveredTo': deliveredTo,
      'lines': [
        {
          'lineType': 'SERVICE',
          'description': 'Brake Overhaul Labor',
          'quantity': '1.00',
          'unitPrice': noPaymentDue ? '0.00' : '600.00',
          'lineTotal': noPaymentDue ? '0.00' : '600.00',
        },
        if (!noPaymentDue)
          {
            'lineType': 'PART',
            'description': 'OEM Brake Pad Set',
            'partNumber': 'BRK-300',
            'quantity': '1',
            'unitPrice': '520.00',
            'lineTotal': '520.00',
          },
      ],
      'payments': payments,
    },
  };
}

void main() {
  testWidgets(
    'Advisor generates invoice, reuses Idempotency-Key on network retry, records payment, and delivers vehicle',
    (tester) async {
      bool hasInvoice = false;
      bool isPaid = false;
      bool isDelivered = false;
      String? deliveredTo;
      int paymentAttempts = 0;
      final List<String?> seenIdemKeys = [];

      final client = MockClient((request) async {
        final path = request.url.path;
        if (request.method == 'GET' && path == '/api/v1/service-orders/300/invoice') {
          if (!hasInvoice) {
            return http.Response(
              jsonEncode({'error': 'No invoice', 'code': 'INVOICE_NOT_FOUND'}),
              404,
            );
          }
          return http.Response(
            jsonEncode(_invoiceJson(
              paymentStatus: isPaid ? 'PAID' : 'UNPAID',
              orderStatus: isDelivered ? 'DELIVERED' : 'COMPLETED',
              amountPaid: isPaid ? '1120.00' : '0.00',
              remainingBalance: isPaid ? '0.00' : '1120.00',
              deliveredTo: deliveredTo,
            )),
            200,
          );
        }
        if (request.method == 'POST' && path == '/api/v1/service-orders/300/invoice') {
          hasInvoice = true;
          return http.Response(
            jsonEncode({
              'created': true,
              ..._invoiceJson(
                paymentStatus: 'UNPAID',
                orderStatus: 'COMPLETED',
              ),
            }),
            201,
          );
        }
        if (request.method == 'POST' &&
            path == '/api/v1/service-orders/300/invoice/payments') {
          paymentAttempts++;
          seenIdemKeys.add(request.headers['Idempotency-Key']);
          if (paymentAttempts == 1) {
            // Simulate transient network failure on first attempt
            throw http.ClientException('Simulated timeout');
          }
          isPaid = true;
          return http.Response(
            jsonEncode({
              'replayed': false,
              'paymentId': 701,
              ..._invoiceJson(
                paymentStatus: 'PAID',
                orderStatus: 'COMPLETED',
                amountPaid: '1120.00',
                remainingBalance: '0.00',
                payments: [
                  {
                    'paymentId': 701,
                    'amount': '1120.00',
                    'paymentMethod': 'CASH',
                    'paymentStatus': 'COMPLETED',
                    'paymentDate': '2026-12-12T18:05:00.000Z',
                  },
                ],
              ),
            }),
            201,
          );
        }
        if (request.method == 'POST' && path == '/api/v1/service-orders/300/deliver') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          isDelivered = true;
          deliveredTo = body['receiverName'] as String;
          return http.Response(
            jsonEncode({
              'replayed': false,
              'serviceOrderId': 300,
              'orderNumber': 'SO-2026-0300',
              'status': 'DELIVERED',
              'deliveredAt': '2026-12-12T18:10:00.000Z',
              'deliveredTo': deliveredTo,
              ..._invoiceJson(
                paymentStatus: 'PAID',
                orderStatus: 'DELIVERED',
                amountPaid: '1120.00',
                remainingBalance: '0.00',
                deliveredTo: deliveredTo,
              ),
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final repo = ServiceOrderRepository(
        baseUrl: 'http://127.0.0.1:3000',
        client: client,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AdvisorInvoiceHandoverScreen(
            serviceOrderId: 300,
            orderNumber: 'SO-2026-0300',
            initialStatus: JobStatus.completed,
            initialFinalCost: '1120.00',
            session: _advisorSession(),
            sessionGeneration: 1,
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Step 1: Generate Invoice
      expect(find.byKey(const Key('generate_invoice_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('generate_invoice_button')));
      await tester.pumpAndSettle();

      expect(find.text('INV-2026-0300'), findsOneWidget);
      expect(find.text('Unpaid'), findsOneWidget);

      // Option A: Complete Handover button is disabled while UNPAID
      final disabledHandover = tester.widget<FilledButton>(
        find.byKey(const Key('complete_handover_button')),
      );
      expect(disabledHandover.onPressed, isNull);

      // Step 2: First payment attempt fails with network error; retry reuses EXACT SAME key!
      final payBtn = find.byKey(const Key('record_payment_button'));
      await tester.ensureVisible(payBtn);
      await tester.tap(payBtn);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('advisor_invoice_error')), findsOneWidget);

      await tester.tap(payBtn);
      await tester.pumpAndSettle();

      expect(seenIdemKeys.length, 2);
      expect(seenIdemKeys[0], isNotNull);
      expect(seenIdemKeys[0], equals(seenIdemKeys[1]));
      expect(find.text('Paid'), findsOneWidget);

      // Step 3: Enter receiver name & complete handover
      final receiverField = find.byKey(const Key('receiver_name_field'));
      await tester.ensureVisible(receiverField);
      await tester.enterText(receiverField, 'Heba Customer');
      final deliverBtn = find.byKey(const Key('complete_handover_button'));
      await tester.ensureVisible(deliverBtn);
      await tester.tap(deliverBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('advisor_delivered_summary_card')), findsOneWidget);
      expect(find.textContaining('Delivered to: Heba Customer'), findsOneWidget);
    },
  );

  testWidgets(
    'Zero-cost invoice shows "No payment due" and enables handover with zero payment card',
    (tester) async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode(_invoiceJson(
            paymentStatus: 'PAID',
            orderStatus: 'COMPLETED',
            totalAmount: '0.00',
            amountPaid: '0.00',
            remainingBalance: '0.00',
            noPaymentDue: true,
          )),
          200,
        );
      });
      final repo = ServiceOrderRepository(
        baseUrl: 'http://127.0.0.1:3000',
        client: client,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AdvisorInvoiceHandoverScreen(
            serviceOrderId: 300,
            orderNumber: 'SO-2026-0300',
            initialStatus: JobStatus.completed,
            session: _advisorSession(),
            sessionGeneration: 1,
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No payment due'), findsWidgets);
      expect(find.byKey(const Key('advisor_payment_card')), findsNothing);
      final handoverBtn = tester.widget<FilledButton>(
        find.byKey(const Key('complete_handover_button')),
      );
      expect(handoverBtn.onPressed, isNotNull);
    },
  );

  testWidgets(
    'Customer Home renders Step 4 Delivered and ServiceDetailsScreen renders read-only Final Invoice at 320x568 1.6x RTL',
    (tester) async {
      final client = MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/v1/customer/home') {
          return http.Response(
            jsonEncode({
              'vehicle': {
                'vehicleId': 80,
                'plateNumber': 'P3C 8080',
                'make': 'Toyota',
                'model': 'Corolla',
                'modelYear': 2022,
                'currentOdometerKm': 42000,
              },
              'activeOrder': {
                'serviceOrderId': 300,
                'orderNumber': 'SO-2026-0300',
                'status': 'DELIVERED',
                'estimatedCompletion': null,
                'statusSummary': 'Your vehicle has been delivered.',
                'waitingReasonLabel': null,
                'cancellationReason': null,
              },
              'upcomingAppointment': null,
            }),
            200,
          );
        }
        if (path == '/api/v1/service-orders/300/details') {
          return http.Response(
            jsonEncode({
              'order': {
                'serviceOrderId': 300,
                'orderNumber': 'SO-2026-0300',
                'status': 'DELIVERED',
                'statusSummary': 'Your vehicle has been delivered.',
                'estimatedCompletion': null,
                'waitingReasonLabel': null,
                'cancellationReason': null,
                'vehicle': {
                  'vehicleId': 80,
                  'plateNumber': 'P3C 8080',
                  'make': 'Toyota',
                  'model': 'Corolla',
                  'modelYear': 2022,
                  'currentOdometerKm': 42000,
                },
              },
              'estimate': null,
            }),
            200,
          );
        }
        if (path == '/api/v1/service-orders/300/invoice') {
          return http.Response(
            jsonEncode(_invoiceJson(
              paymentStatus: 'PAID',
              orderStatus: 'DELIVERED',
              amountPaid: '1120.00',
              remainingBalance: '0.00',
              deliveredTo: 'Heba Customer',
            )),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final repo = ServiceOrderRepository(
        baseUrl: 'http://127.0.0.1:3000',
        client: client,
      );

      // Test at 320x568 with 1.6x text scale & RTL
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.6),
            ),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: child!,
            ),
          ),
          home: CustomerHomeScreen(
            mode: AppMode.live,
            session: _customerSession(),
            sessionGeneration: 1,
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Delivered'), findsWidgets);
      final cta = find.byKey(const Key('view_service_details_button'));
      await tester.ensureVisible(cta);
      await tester.tap(cta);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('customer_invoice_card')), findsOneWidget);
      expect(find.text('INV-2026-0300'), findsOneWidget);
      expect(find.text('Paid'), findsOneWidget);
      expect(find.textContaining('Handed over to Heba Customer'), findsOneWidget);
    },
  );

  testWidgets(
    'AdvisorInvoiceHandoverScreen discards stale data and stale errors when sessionGeneration changes',
    (tester) async {
      final completer = Completer<http.Response>();
      bool sessionActive = true;

      final client = MockClient((_) => completer.future);
      final repo = ServiceOrderRepository(
        baseUrl: 'http://127.0.0.1:3000',
        client: client,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AdvisorInvoiceHandoverScreen(
            serviceOrderId: 300,
            orderNumber: 'SO-2026-0300',
            initialStatus: JobStatus.completed,
            session: _advisorSession(),
            sessionGeneration: 1,
            repository: repo,
            isSessionActive: (gen, uid) => sessionActive && gen == 1 && uid == 1,
          ),
        ),
      );
      await tester.pump();

      // Simulate logout / account switch before in-flight error returns
      sessionActive = false;
      completer.complete(
        http.Response(jsonEncode({'error': 'Stale error should be ignored'}), 500),
      );
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byKey(const Key('advisor_invoice_error')), findsNothing);
    },
  );
}

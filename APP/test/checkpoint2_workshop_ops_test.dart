import 'dart:convert';
import 'package:car_maintenance_app/src/app/admin_workspace_screen.dart';
import 'package:car_maintenance_app/src/app/customer_home_screen.dart';
import 'package:car_maintenance_app/src/storage/api_config.dart';
import 'package:car_maintenance_app/src/storage/auth_repository.dart';
import 'package:car_maintenance_app/src/storage/service_order_repository.dart';
import 'package:car_maintenance_app/src/styles/app_theme.dart';
import 'package:car_maintenance_app/src/utils/app_enums.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _adminSession = AuthSession(
  token: 'admin-token',
  userId: 900,
  username: 'admin_test',
  role: UserRole.admin,
  fullName: 'Admin Test',
);

const _custSession = AuthSession(
  token: 'cp2-cust-token',
  userId: 51,
  username: 'customer_cp2',
  role: UserRole.customer,
  fullName: 'CP2 Customer',
);

void main() {
  testWidgets(
    'Admin Workspace shows status counts, overdue jobs, low stock, and evaluates reminders',
    (tester) async {
      final client = MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/v1/admin/overview') {
          return http.Response(
            jsonEncode({
              'statusCounts': {
                'PENDING': 2,
                'IN_SERVICE': 3,
                'WAITING_FOR_PARTS': 1,
                'COMPLETED': 1,
                'DELIVERED': 4,
                'CANCELLED': 1,
              },
              'overdueOrders': [
                {
                  'serviceOrderId': 77,
                  'orderNumber': 'SO-2026-0077',
                  'status': 'IN_SERVICE',
                  'customerName': 'Overdue Owner',
                  'plateNumber': 'OVR 77',
                },
              ],
              'lowStockParts': [
                {
                  'partId': 5,
                  'partNumber': 'PAD-5',
                  'name': 'Brake Pad',
                  'quantityInStock': 1,
                  'reorderLevel': 3,
                },
              ],
            }),
            200,
          );
        }
        if (path == '/api/v1/admin/reminders/evaluate') {
          return http.Response(
            jsonEncode({'evaluatedCount': 4, 'dueCount': 1, 'reminders': []}),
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
          home: AdminWorkspaceScreen(
            session: _adminSession,
            sessionGeneration: 1,
            repository: repo,
            onSignOut: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('admin_status_counts_card')), findsOneWidget);
      expect(find.textContaining('SO-2026-0077'), findsOneWidget);
      expect(find.textContaining('Brake Pad'), findsOneWidget);

      final btn = find.byKey(const Key('admin_evaluate_reminders_button'));
      await tester.ensureVisible(btn);
      await tester.tap(btn);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('admin_reminder_banner')), findsOneWidget);
    },
  );

  testWidgets(
    'Customer notifications feed lists owner notifications and marks one read',
    (tester) async {
      bool marked = false;
      final client = MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/v1/customer/home') {
          return http.Response(
            jsonEncode({
              'vehicle': null,
              'activeOrder': null,
              'upcomingAppointment': null,
            }),
            200,
          );
        }
        if (path == '/api/v1/customer/notifications') {
          return http.Response(
            jsonEncode({
              'notifications': [
                {
                  'notificationId': 31,
                  'notificationType': 'SERVICE_REMINDER',
                  'message': 'Maintenance due: Oil change is due.',
                  'isRead': false,
                },
              ],
            }),
            200,
          );
        }
        if (path == '/api/v1/customer/notifications/31/read') {
          marked = true;
          return http.Response(
            jsonEncode({'notificationId': 31, 'isRead': true}),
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
          home: CustomerHomeScreen(
            mode: AppMode.live,
            session: _custSession,
            sessionGeneration: 1,
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('customer_notifications_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('customer_notifications_sheet')), findsOneWidget);
      expect(find.text('Maintenance due: Oil change is due.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('notification_read_31')));
      await tester.pumpAndSettle();
      expect(marked, isTrue);
      expect(find.byKey(const Key('notification_read_31')), findsNothing);
    },
  );
}

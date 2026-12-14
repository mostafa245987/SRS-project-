import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:car_maintenance_app/src/components/change_feedback.dart';
import 'package:car_maintenance_app/src/components/status_badge.dart';
import 'package:car_maintenance_app/src/components/workshop_metrics.dart';
import 'package:car_maintenance_app/src/app/login_screen.dart';
import 'package:car_maintenance_app/src/app/customer_home_screen.dart';
import 'package:car_maintenance_app/src/app/admin_workspace_screen.dart';
import 'package:car_maintenance_app/src/app/admin_directory.dart';
import 'package:car_maintenance_app/src/app/service_details_screen.dart';
import 'package:car_maintenance_app/src/storage/service_order_repository.dart';
import 'package:car_maintenance_app/src/storage/mock_customer_home_data.dart';
import 'package:car_maintenance_app/src/storage/admin_section.dart';
import 'package:car_maintenance_app/src/storage/auth_repository.dart';
import 'package:car_maintenance_app/src/styles/app_theme.dart';
import 'package:car_maintenance_app/src/utils/app_enums.dart';

class Fixture extends ServiceOrderRepository {
  int revision = 1;
  @override
  Future<Map<String, dynamic>> fetchAdminOverview({
    required String token,
  }) async => {
    'statusCounts': {
      'PENDING': 6,
      'IN_SERVICE': 9,
      'WAITING_FOR_PARTS': 3,
      'COMPLETED': 5,
      'DELIVERED': 8,
      'CANCELLED': 1,
    },
    'overdueOrders': [
      {
        'orderNumber': 'SO-124',
        'status': 'IN_SERVICE',
        'customerName': 'Alex Demo',
        'plateNumber': 'ABC 842',
      },
    ],
    'lowStockParts': [
      {
        'name': 'Oil filter',
        'partNumber': 'OF-24',
        'quantityInStock': 2,
        'reorderLevel': 5,
      },
    ],
  };
  @override
  Future<List<Map<String, dynamic>>> fetchAdminRecords({
    required String token,
    required AdminSection section,
  }) async => [
    for (int i = 0; i < 3; i++)
      {
        'employeeId': 5 + i,
        'fullName': ['Samir Mostafa', 'Maya Ali', 'Adam Adel'][i],
        'username': 'sample${i + 1}',
        'role': i == 1 ? 'SERVICE_ADVISOR' : 'TECHNICIAN',
        'email': 'sample${i + 1}@example.invalid',
        'isActive': i != 2,
      },
  ];
  @override
  Future<ServiceOrderDetails> fetchServiceOrderDetails({
    required String token,
    required int serviceOrderId,
    DateTime? nowUtc,
  }) async => ServiceOrderDetails(
    serviceOrderId: 1,
    orderNumber: 'SO-2026-0142',
    status: JobStatus.pending,
    statusSummary: 'Your estimate is ready for review.',
    vehicle: const DemoVehicleSummary(
      plateNumber: 'ABC 842',
      make: 'Toyota',
      model: 'Corolla',
      modelYear: 2022,
      currentOdometerKm: 42500,
    ),
    estimate: ServiceOrderEstimate(
      revisionId: revision,
      versionNumber: revision,
      versionHash: 'mock',
      currency: 'EGP',
      servicesSubtotalCents: 45000,
      partsSubtotalCents: 0,
      totalCents: 45000,
      servicesSubtotal: '450.00',
      partsSubtotal: '0.00',
      total: '450.00',
      items: const [
        EstimateLineItem(
          lineType: 'SERVICE',
          description: 'Oil and filter change',
          quantity: '1',
          unitPriceCents: 45000,
          unitPrice: '450.00',
          lineTotalCents: 45000,
          lineTotal: '450.00',
        ),
      ],
      decisionHistory: [],
    ),
  );
}

final repo = Fixture();
AuthSession session(UserRole role) => AuthSession(
  token: 'fixture',
  userId: 1,
  username: 'sample',
  role: role,
  fullName: 'Test User',
);
Widget page(String n) => switch (n) {
  'admin' => AdminWorkspaceScreen(
    session: session(UserRole.admin),
    sessionGeneration: 1,
    repository: repo,
    onSignOut: () {},
  ),
  'employees' => AdminDirectory(
    section: AdminSection.employees,
    repository: repo,
    token: 'fixture',
    userId: 1,
    isCurrent: () => true,
    onClose: () {},
  ),
  'home' => const CustomerHomeScreen(),
  'details' => ServiceDetailsScreen(
    serviceOrderId: 1,
    session: session(UserRole.customer),
    sessionGeneration: 1,
    repository: repo,
  ),
  _ => Builder(
    builder: (ctx) => LoginScreen(
      authRepository: AuthRepository(),
      activationRepository: repo,
      onSignedIn: (_) {},
      onOpenDemoMode: () {},
    ),
  ),
};

Widget host(
  Widget screen, {
  TextDirection direction = TextDirection.ltr,
  bool reduced = false,
  bool large = false,
}) => MaterialApp(
  theme: AppTheme.lightTheme,
  home: screen,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      disableAnimations: reduced,
      textScaler: TextScaler.linear(large ? 1.6 : 1),
    ),
    child: Directionality(textDirection: direction, child: child!),
  ),
);

void main() {
  testWidgets('The rendered quote moves only on a new revision and settles', (
    t,
  ) async {
    final fixture = Fixture();
    await t.pumpWidget(
      host(
        ServiceDetailsScreen(
          serviceOrderId: 1,
          session: session(UserRole.customer),
          sessionGeneration: 1,
          repository: fixture,
        ),
      ),
    );
    await t.pumpAndSettle();
    Offset position() => t
        .widget<SlideTransition>(
          find
              .ancestor(
                of: find.byKey(const Key('details_estimate_version')),
                matching: find.byType(SlideTransition),
              )
              .first,
        )
        .position
        .value;
    Future<void> refresh() async {
      await t.tap(find.byKey(const Key('details_refresh_button')));
      await t.pump();
      await t.pump();
    }

    expect(position(), Offset.zero);
    await refresh();
    expect(position(), Offset.zero);
    fixture.revision++;
    await refresh();
    expect(position().dy, greaterThan(0));
    await t.pump(const Duration(milliseconds: 260));
    expect(position(), Offset.zero);
  });
  testWidgets(
    'Sign-in uses zero-duration reduced feedback and readable CTA text',
    (t) async {
      await t.pumpWidget(host(page('login'), reduced: true));
      await t.pumpAndSettle();
      for (final key in [
        'login_submit_button',
        'open_owner_activation',
        'open_demo_mode_button',
      ]) {
        expect(
          t
              .widget<ButtonStyleButton>(find.byKey(Key(key)))
              .style!
              .animationDuration,
          Duration.zero,
        );
      }
      final text = find.text('Sign In');
      final fg = t
          .renderObject<RenderParagraph>(
            find.descendant(of: text, matching: find.byType(RichText)),
          )
          .text
          .style!
          .color!;
      final decoration =
          t
                  .renderObject<RenderDecoratedBox>(
                    find
                        .ancestor(of: text, matching: find.byType(DecoratedBox))
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      for (final bg in decoration.gradient!.colors) {
        expect(
          (bg.computeLuminance() + .05) / (fg.computeLuminance() + .05),
          greaterThanOrEqualTo(4.5),
        );
      }
    },
  );

  for (final dir in TextDirection.values) {
    testWidgets('Compact 320x568 at 1.6x $dir keeps content readable', (
      t,
    ) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      for (final name in ['login', 'admin', 'employees', 'home', 'details']) {
        await t.pumpWidget(host(page(name), direction: dir, large: true));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: name);
        if (name == 'login') {
          for (final label in [
            'Sign In',
            'Activate account',
            'Explore Demo Mode',
            'Uses sample data',
          ]) {
            await t.ensureVisible(find.text(label));
            await t.pumpAndSettle();
            expect(find.text(label).hitTestable(), findsOneWidget);
          }
        }
        if (name == 'admin') {
          expect(
            t.getTopLeft(find.text('All orders')).dy,
            lessThan(t.getTopLeft(find.text('In service')).dy),
          );
          await t.ensureVisible(find.text('Waiting for Parts'));
        }
        if (name == 'details') {
          expect(find.text('Oil and filter change'), findsOneWidget);
        }
        if (name == 'employees') expect(find.text('SM'), findsOneWidget);
      }
    });
  }
  testWidgets('Status bar shows zero orders and a proportional labeled split', (
    t,
  ) async {
    await t.pumpWidget(
      host(const Scaffold(body: JobDistribution(counts: {'PENDING': 0}))),
    );
    final bar = find.byKey(const Key('job_distribution_bar'));
    expect(bar, findsNothing);
    expect(find.text('No orders yet.'), findsOneWidget);
    await t.pumpWidget(
      host(
        const Scaffold(
          body: JobDistribution(
            counts: {'PENDING': 1, 'IN_SERVICE': 3, 'DELIVERED': 0},
          ),
        ),
      ),
    );
    expect(find.text('In Service'), findsOneWidget);
    expect(find.textContaining('3  ·  75.0%'), findsOneWidget);
    final segments = find.descendant(
      of: bar,
      matching: find.byType(ColoredBox),
    );
    expect(segments, findsNWidgets(2));
    expect(t.getSize(segments.last).width, 3 * t.getSize(segments.first).width);
  });
  testWidgets(
    'Only a changed value moves, same-value rebuilds preserve progress and settle',
    (t) async {
      Future<void> show(int v) => t.pumpWidget(
        host(ChangeFeedback(value: v, child: Text('Version $v'))),
      );
      Offset position() => t
          .widget<SlideTransition>(
            find.descendant(
              of: find.byType(ChangeFeedback),
              matching: find.byType(SlideTransition),
            ),
          )
          .position
          .value;
      await show(1);
      expect(position(), Offset.zero);
      await show(2);
      expect(position().dy, greaterThan(0));
      await t.pump(const Duration(milliseconds: 100));
      final midway = position();
      await show(2);
      expect(position(), midway);
      await t.pump(const Duration(milliseconds: 150));
      expect(position(), Offset.zero);
      await show(2);
      expect(position(), Offset.zero);
    },
  );
  testWidgets(
    'Reduced motion and hidden tabs skip changes, waiting stays static',
    (t) async {
      Future<void> show(
        int v, {
        bool reduced = false,
        bool hidden = false,
        bool paused = false,
      }) async {
        await t.pumpWidget(
          host(
            TickerMode(
              enabled: !hidden,
              child: ChangeFeedback(
                value: v,
                paused: paused,
                child: const Text('Status'),
              ),
            ),
            reduced: reduced,
          ),
        );
        expect(
          t
              .widget<SlideTransition>(
                find.descendant(
                  of: find.byType(ChangeFeedback),
                  matching: find.byType(SlideTransition),
                ),
              )
              .position
              .value,
          Offset.zero,
        );
      }

      await show(0, paused: true);
      await show(1, paused: true);
      await show(2, reduced: true);
      await show(3, hidden: true);
      await show(3);
      await t.pumpWidget(
        host(
          const CustomerHomeScreen(
            initialScenario: CustomerHomeScenario.waitingForPartsUnknownEta,
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        t.widget<ChangeFeedback>(find.byType(ChangeFeedback)).paused,
        isTrue,
      );
      expect(t.binding.transientCallbackCount, 0);
    },
  );
  testWidgets('Rendered service badges and pending quote meet text contrast', (
    t,
  ) async {
    void check(String label, {bool amber = false}) {
      final text = find.text(label);
      final rich = find.descendant(of: text, matching: find.byType(RichText));
      final fg = t.renderObject<RenderParagraph>(rich).text.style!.color!;
      final background = find
          .ancestor(of: text, matching: find.byType(DecoratedBox))
          .first;
      final bg =
          (t.renderObject<RenderDecoratedBox>(background).decoration
                  as BoxDecoration)
              .color!;
      if (amber) {
        expect(fg, const Color(0xff8a3b0c));
        expect(bg, const Color(0xfffef3c7));
      }
      expect(
        (bg.computeLuminance() + .05) / (fg.computeLuminance() + .05),
        greaterThanOrEqualTo(4.5),
        reason: label,
      );
    }

    await t.pumpWidget(
      host(
        Scaffold(
          body: Column(
            children: [
              for (final status in JobStatus.values)
                StatusBadge(status: status),
            ],
          ),
        ),
      ),
    );
    for (final status in JobStatus.values) {
      check(status.label, amber: status == JobStatus.waitingForParts);
    }
    await t.pumpWidget(host(page('details')));
    await t.pumpAndSettle();
    check('Pending Review', amber: true);
    await t.pumpWidget(host(page('employees')));
    await t.pumpAndSettle();
    check('Inactive');
  });
}

import 'package:car_maintenance_app/src/app/login_screen.dart';
import 'package:car_maintenance_app/src/app/owner_activation_screen.dart';
import 'package:car_maintenance_app/src/app/advisor_intake_screen.dart';
import 'package:car_maintenance_app/src/app/technician_orders_screen.dart';
import 'package:car_maintenance_app/src/app/admin_workspace_screen.dart';
import 'package:car_maintenance_app/src/app/admin_directory.dart';
import 'package:car_maintenance_app/src/storage/admin_section.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/testing.dart';
import 'package:car_maintenance_app/src/app/customer_home_screen.dart';
import 'package:car_maintenance_app/src/app/service_details_screen.dart';
import 'package:car_maintenance_app/src/storage/api_config.dart';
import 'package:car_maintenance_app/src/storage/service_order_repository.dart';
import 'package:car_maintenance_app/src/storage/mock_customer_home_data.dart';
import 'package:car_maintenance_app/src/storage/auth_repository.dart';
import 'package:car_maintenance_app/src/styles/app_theme.dart';
import 'package:car_maintenance_app/src/styles/appearance_scope.dart';
import 'package:car_maintenance_app/src/utils/app_enums.dart';

class PreviewRepository extends ServiceOrderRepository {
  PreviewRepository()
    : super(
        client: MockClient(
          (_) async => throw StateError('No network in preview'),
        ),
      );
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
  Future<List<AdvisorCustomerOption>> fetchAdvisorIntakeOptions({
    required String token,
  }) async => const [
    AdvisorCustomerOption(
      customerId: 22,
      fullName: 'Sam Demo',
      phone: '00000000',
      vehicles: [
        AdvisorVehicleOption(
          vehicleId: 1,
          plateNumber: 'ABC 4821',
          make: 'Toyota',
          model: 'Corolla',
          modelYear: 2022,
          currentOdometerKm: 48250,
        ),
      ],
    ),
  ];
  @override
  Future<List<AdvisorOrderSummary>> fetchAdvisorOrders({
    required String token,
    DateTime? nowUtc,
  }) async => const [
    AdvisorOrderSummary(
      serviceOrderId: 1,
      orderNumber: 'SO-2026-0142',
      status: JobStatus.pending,
      customerName: 'Sam Demo',
      plateNumber: 'ABC 4821',
      vehicleName: 'Toyota Corolla',
      odometerInKm: 48250,
      reportedProblem: 'Inspection',
    ),
  ];
  @override
  Future<List<TechnicianOrderSummary>> fetchTechnicianOrders({
    required String token,
  }) async => const [
    TechnicianOrderSummary(
      serviceOrderId: 1,
      orderNumber: 'SO-2026-0142',
      status: JobStatus.pending,
      plateNumber: 'ABC 4821',
      vehicleName: 'Toyota Corolla',
      reportedProblem: 'Inspection',
      allowedNextStatuses: ['IN_SERVICE'],
      estimateApproved: true,
    ),
    TechnicianOrderSummary(
      serviceOrderId: 2,
      orderNumber: 'SO-2026-0154',
      status: JobStatus.waitingForParts,
      plateNumber: 'TST 241',
      vehicleName: 'Honda City',
      reportedProblem: 'Brakes',
      allowedNextStatuses: [],
    ),
  ];
  final revision = 1;
  @override
  Future<CustomerHomeDemoState> fetchCustomerHome({
    required String token,
    DateTime? nowUtc,
  }) async => MockCustomerHomeData.stateFor(CustomerHomeScenario.activeWithEta);
  @override
  Future<List<Map<String, dynamic>>> fetchCustomerVehicles({
    required String token,
  }) async => [
    {
      'vehicleId': 1,
      'make': 'Toyota',
      'model': 'Corolla',
      'modelYear': 2022,
      'currentOdometerKm': 48250,
      'plateNumber': 'ABC 4821',
      'orderCount': 1,
    },
  ];
  @override
  Future<List<Map<String, dynamic>>> fetchActiveServiceTypes({
    required String token,
  }) async => [
    {'serviceTypeId': 1, 'name': 'Oil change'},
    {'serviceTypeId': 2, 'name': 'Inspection'},
  ];
  @override
  Future<List<Map<String, dynamic>>> fetchCustomerNotifications({
    required String token,
  }) async => [
    {
      'notificationId': 1,
      'message':
          'Your estimated pickup time has changed. Check your service details.',
      'isRead': false,
    },
    {
      'notificationId': 2,
      'message': 'Your vehicle is now in service.',
      'isRead': true,
    },
  ];
  @override
  Future<List<Map<String, dynamic>>> fetchAppointments({
    required String token,
  }) async => [];
  @override
  Future<Map<String, dynamic>> fetchVehicleHistory({
    required String token,
    required int vehicleId,
  }) async => {
    'history': <Map<String, dynamic>>[
      {
        'serviceOrderId': 1,
        'orderNumber': 'SO-2026-0142',
        'status': 'DELIVERED',
        'odometerInKm': 48250,
        'services': [
          {'name': 'Oil change', 'quantity': '1'},
        ],
        'parts': [],
        'finalCost': '450.00',
        'hasInvoice': true,
      },
    ],
  };
  @override
  Future<ServiceInvoiceDetails?> fetchInvoice({
    required String token,
    required int serviceOrderId,
    bool allowNotFound = false,
    DateTime? nowUtc,
  }) async => const ServiceInvoiceDetails(
    invoiceId: 2,
    invoiceNumber: 'INV-2026-0142',
    serviceOrderId: 2,
    orderNumber: 'SO-2026-0142',
    orderStatus: JobStatus.completed,
    currency: 'EGP',
    servicesTotal: '450.00',
    partsTotal: '0.00',
    discount: '0.00',
    totalAmount: '450.00',
    amountPaid: '0.00',
    remainingBalance: '450.00',
    paymentStatus: 'UNPAID',
    noPaymentDue: false,
    lines: [],
    payments: [],
  );
  @override
  Future<ServiceOrderDetails> fetchServiceOrderDetails({
    required String token,
    required int serviceOrderId,
    DateTime? nowUtc,
  }) async => ServiceOrderDetails(
    serviceOrderId: serviceOrderId,
    orderNumber: 'SO-2026-0142',
    status: serviceOrderId == 2 ? JobStatus.completed : JobStatus.pending,
    statusSummary: serviceOrderId == 2
        ? 'Service is complete and your vehicle is ready for pickup.'
        : 'Your estimate is ready for review.',
    vehicle: const DemoVehicleSummary(
      plateNumber: 'ABC 4821',
      make: 'Toyota',
      model: 'Corolla',
      modelYear: 2022,
      currentOdometerKm: 48250,
    ),
    estimate: serviceOrderId == 2
        ? null
        : ServiceOrderEstimate(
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

final repo = PreviewRepository();
const owner = AuthSession(
  token: 'fixture',
  userId: 1,
  username: 'sample',
  role: UserRole.customer,
  fullName: 'Test User',
);
const pages = [
  'home',
  'booking',
  'vehicles',
  'history',
  'notifications',
  'details',
  'invoice',
];
const staffPages = [
  "signin",
  "activation",
  "recovery",
  "advisor",
  "technician",
  "admin",
  "employees",
];
AuthSession staff(UserRole role) => AuthSession(
  token: 'mock',
  userId: 5,
  username: 'alex',
  role: role,
  fullName: 'Alex Demo',
);
Widget screen(String name) => switch (name) {
  'signin' => LoginScreen(
    authRepository: AuthRepository(
      client: MockClient((_) async => throw StateError('Preview')),
    ),
    activationRepository: repo,
    onSignedIn: (_) {},
    onOpenDemoMode: () {},
  ),
  'activation' || 'recovery' => OwnerActivationScreen(
    repository: repo,
    isCurrent: () => true,
    recovery: name == 'recovery',
  ),
  'advisor' => AdvisorIntakeScreen(
    session: staff(UserRole.serviceAdvisor),
    repository: repo,
    onSignOut: () {},
  ),
  'technician' => TechnicianOrdersScreen(
    session: staff(UserRole.technician),
    repository: repo,
    onSignOut: () {},
  ),
  'admin' => AdminWorkspaceScreen(
    session: staff(UserRole.admin),
    repository: repo,
    sessionGeneration: 1,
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
  _ => customerScreen(name),
};
Widget customerScreen(String name) => name == 'details' || name == 'invoice'
    ? ServiceDetailsScreen(
        serviceOrderId: name == 'invoice' ? 2 : 1,
        session: owner,
        sessionGeneration: 1,
        repository: repo,
      )
    : CustomerHomeScreen(
        mode: AppMode.live,
        session: owner,
        repository: repo,
        onSignOut: () {},
      );
final capture = GlobalKey();
Widget render(
  String name,
  bool dark,
  bool ar,
  bool compact, {
  Widget? override,
  bool reduced = false,
}) {
  final size = compact ? const Size(320, 568) : const Size(390, 844);
  return AppearanceScope(
    key: UniqueKey(),
    isDark: dark,
    arabic: ar,
    toggle: () {},
    language: () {},
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      locale: Locale(ar ? 'ar' : 'en'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: override ?? screen(name),
      builder: (ctx, body) => Center(
        child: RepaintBoundary(
          key: capture,
          child: SizedBox.fromSize(
            size: size,
            child: MediaQuery(
              data: MediaQuery.of(ctx).copyWith(
                disableAnimations: reduced,
                size: size,
                padding: EdgeInsets.zero,
                viewPadding: EdgeInsets.zero,
                textScaler: TextScaler.linear(compact ? 1.6 : 1),
              ),
              child: body!,
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  for (final family in ['Outfit', 'Cairo']) {
    final font = FontLoader(family)
      ..addFont(rootBundle.load('assets/fonts/$family.ttf'));
    await font.load();
  }
  FlutterError.onError = (e) =>
      debugPrint('GALLERY_ERROR ${e.exceptionAsString().split("\n").first}');
  for (final compact in [false, true]) {
    for (final dark in [true, false]) {
      for (final ar in [false, true]) {
        for (final name
            in const bool.fromEnvironment('CUSTOMERS') ? pages : staffPages) {
          runApp(render(name, dark, ar, compact));
          await Future.delayed(const Duration(milliseconds: 550));
          await binding.endOfFrame;
          final index = pages.indexOf(name);
          void select(Element e) {
            final w = e.widget;
            if (index > 0 && index < 4 && w is NavigationBar) {
              w.onDestinationSelected!(index);
            }
            if (name == 'notifications' &&
                w is IconButton &&
                w.key == const Key('customer_notifications_button')) {
              w.onPressed!();
            }
            e.visitChildren(select);
          }

          capture.currentContext!.visitChildElements(select);
          await Future.delayed(const Duration(milliseconds: 530));
          await binding.endOfFrame;
          final image =
              await (capture.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: compact ? 1 : 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          final file =
              '$name-${dark ? "dark" : "light"}-${ar ? "ar" : "en"}${compact ? "-large" : ""}';
          await File('${Directory.systemTemp.path}/$file.png')
              .writeAsBytes(png!.buffer.asUint8List());
          image.dispose();
          debugPrint('GALLERY_OK $file');
        }
      }
    }
  }
  debugPrint('GALLERY_DONE');
}

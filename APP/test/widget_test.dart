import 'package:car_maintenance_app/src/app/app.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('App boots to AutoCare Customer Home', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const CarMaintenanceApp());
    expect(find.text('AutoCare'), findsOneWidget);
  });
}

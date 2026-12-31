import 'package:drivecare/app_state.dart';
import 'package:drivecare/main.dart';
import 'package:drivecare/screens/settings_screen.dart';
import 'package:drivecare/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Splash shows the DriveCare brand and reaches sign in', (
    tester,
  ) async {
    await tester.pumpWidget(const DriveCareApp());
    await tester.pump();

    expect(find.text('AutoCare'), findsWidgets);
    expect(find.text("Your Car's Best Friend"), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(seconds: 7));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Sign In'), findsWidgets);
    expect(find.text('Email / Phone'), findsWidgets);
  });

  testWidgets('Sign out asks for confirmation', (tester) async {
    final state = AppState()..signIn(name: 'Alex');
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          home: const Scaffold(body: SettingsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final signOut = find.text('Sign Out');
    await tester.scrollUntilVisible(
      signOut,
      300,
      scrollable: find.byType(Scrollable),
    );
    await tester.tap(signOut);
    await tester.pumpAndSettle();

    expect(find.text('Sign out of AutoCare?'), findsOneWidget);
  });
}

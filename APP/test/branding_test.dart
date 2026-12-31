import 'dart:io';

import 'package:drivecare/app_state.dart';
import 'package:drivecare/i18n.dart';
import 'package:drivecare/screens/login_screen.dart';
import 'package:drivecare/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('no user-facing DriveCare strings remain in lib', () {
    final offenders = <String>[];
    final quoted = RegExp('''['"]DriveCare''');
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final lines = entity.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (quoted.hasMatch(lines[i])) {
          offenders.add('${entity.path}:${i + 1}');
        }
      }
    }
    expect(offenders, isEmpty, reason: 'Found: ${offenders.join(', ')}');
  });

  test('the brand reads AutoCare in both languages', () {
    expect(stringsFor('appName'), ['AutoCare', 'أوتو كير']);
    expect(stringsFor('assistant'), ['Ask AutoCare', 'اسأل أوتو كير']);
  });

  testWidgets('the login screen shows AutoCare branding', (tester) async {
    final state = AppState();
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const LoginScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('AutoCare'), findsWidgets);
    expect(find.text('DriveCare'), findsNothing);
    expect(find.text('Continue in Offline Demo'), findsOneWidget);
  });
}

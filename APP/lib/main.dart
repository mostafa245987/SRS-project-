import 'src/styles/appearance_scope.dart';

import 'package:flutter/material.dart';

import 'src/app/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(CarMaintenanceApp(preferences: await UiPreferences.load()));
}

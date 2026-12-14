import 'package:flutter/material.dart';

import '../storage/api_config.dart';
import '../storage/auth_repository.dart';
import '../storage/storage_service.dart';
import '../styles/app_theme.dart';
import '../styles/appearance_scope.dart';

import 'package:flutter_localizations/flutter_localizations.dart';

import '../utils/app_enums.dart';
import 'admin_workspace_screen.dart';
import 'advisor_intake_screen.dart';
import 'customer_home_screen.dart';
import 'login_screen.dart';
import 'technician_orders_screen.dart';

class CarMaintenanceApp extends StatefulWidget {
  const CarMaintenanceApp({
    super.key,
    this.storage,
    this.preferences = const UiPreferences(),
    this.initialDemoMode = false,
  });

  final UiPreferences preferences;
  final StorageService? storage;
  final bool initialDemoMode;

  @override
  State<CarMaintenanceApp> createState() => _CarMaintenanceAppState();
}

class _CarMaintenanceAppState extends State<CarMaintenanceApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final StorageService _storage;
  AuthSession? _session;
  late bool _demoMode;
  late UiPreferences _ui;
  void _change(UiPreferences next) {
    setState(() => _ui = next);
    next.save();
  }

  @override
  void initState() {
    super.initState();
    _ui = widget.preferences;
    _storage = widget.storage ?? StorageService();
    _demoMode = widget.initialDemoMode;
  }

  void _handleSignedIn(AuthSession session) {
    _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    setState(() {
      _session = session;
      _demoMode = false;
    });
  }

  void _handleSignOut() {
    _storage.auth.logout();
    _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    setState(() {
      _session = null;
      _demoMode = false;
    });
  }

  void _openDemoMode() {
    setState(() {
      _demoMode = true;
    });
  }

  void _exitDemoMode() {
    setState(() {
      _demoMode = false;
    });
  }

  Widget _buildHome() {
    if (_demoMode) {
      return CustomerHomeScreen(
        mode: AppMode.demo,
        onExitDemoMode: _exitDemoMode,
      );
    }

    final session = _session;
    if (session == null) {
      return LoginScreen(
        authRepository: _storage.auth,
        activationRepository: _storage.serviceOrders,
        onSignedIn: _handleSignedIn,
        onOpenDemoMode: _openDemoMode,
      );
    }

    final gen = _storage.auth.sessionGeneration;
    switch (session.role) {
      case UserRole.customer:
        return CustomerHomeScreen(
          key: ValueKey('cust_${session.userId}_$gen'),
          mode: AppMode.live,
          session: session,
          sessionGeneration: gen,
          isSessionActive: _storage.auth.isSessionActive,
          repository: _storage.serviceOrders,
          onSignOut: _handleSignOut,
        );
      case UserRole.technician:
        return TechnicianOrdersScreen(
          key: ValueKey('tech_${session.userId}_$gen'),
          session: session,
          sessionGeneration: gen,
          isSessionActive: _storage.auth.isSessionActive,
          repository: _storage.serviceOrders,
          onSignOut: _handleSignOut,
        );
      case UserRole.serviceAdvisor:
        return AdvisorIntakeScreen(
          key: ValueKey('adv_${session.userId}_$gen'),
          session: session,
          sessionGeneration: gen,
          isSessionActive: _storage.auth.isSessionActive,
          repository: _storage.serviceOrders,
          onSignOut: _handleSignOut,
        );
      case UserRole.admin:
        return AdminWorkspaceScreen(
          key: ValueKey('admin_${session.userId}_$gen'),
          session: session,
          sessionGeneration: gen,
          isSessionActive: _storage.auth.isSessionActive,
          repository: _storage.serviceOrders,
          onSignOut: _handleSignOut,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final light = AppTheme.lightTheme;
    return AppearanceScope(
      isDark: _ui.dark,
      arabic: _ui.arabic,
      toggle: () => _change(UiPreferences(dark: !_ui.dark, arabic: _ui.arabic)),
      language: () =>
          _change(UiPreferences(dark: _ui.dark, arabic: !_ui.arabic)),
      child: MaterialApp(
        navigatorKey: _navigatorKey,
        supportedLocales: const [Locale('en'), Locale('ar')],
        locale: Locale(_ui.arabic ? 'ar' : 'en'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        title: 'AutoCare',
        debugShowCheckedModeBanner: false,
        theme: light,
        darkTheme: AppTheme.darkTheme,
        themeMode: _ui.dark ? ThemeMode.dark : ThemeMode.light,
        themeAnimationDuration: Duration.zero,
        home: _buildHome(),
      ),
    );
  }
}

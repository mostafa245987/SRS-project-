import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_state.dart';
import 'screens/assistant_screen.dart';
import 'screens/biometric_screen.dart';
import 'screens/booking_screen.dart';
import 'screens/diagnostics_screen.dart';
import 'screens/loading_screen.dart';
import 'screens/login_screen.dart';
import 'screens/otp_screen.dart';
import 'screens/roadside_screen.dart';
import 'screens/signup_screen.dart';
import 'screens/splash_screen.dart';
import 'shells/role_shell.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DriveCareApp());
}

class DriveCareApp extends StatefulWidget {
  const DriveCareApp({super.key});

  @override
  State<DriveCareApp> createState() => _DriveCareAppState();
}

class _DriveCareAppState extends State<DriveCareApp> {
  final AppState _state = AppState();

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  Route<void> _page(Widget child, RouteSettings settings) {
    return PageRouteBuilder<void>(
      settings: settings,
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (context, animation, secondaryAnimation) => child,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.02),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  Route<void> _onGenerateRoute(RouteSettings settings) {
    final page = switch (settings.name) {
      '/loading' => const LoadingScreen(),
      '/login' => const LoginScreen(),
      '/signup' => const SignUpScreen(),
      '/biometric' => const BiometricScreen(),
      '/verify' => const OtpScreen(),
      '/home' => const RoleShell(),
      '/diagnostics' => const DiagnosticsScreen(),
      '/roadside' => const RoadsideScreen(),
      '/booking' => const BookingScreen(),
      '/assistant' => const AssistantScreen(),
      _ => const SplashScreen(),
    };
    return _page(page, settings);
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: _state,
      child: ListenableBuilder(
        listenable: _state,
        builder: (context, _) {
          final dark = _state.isDark;
          final overlay =
              (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
                  .copyWith(
                    statusBarColor: Colors.transparent,
                    systemNavigationBarColor: dark
                        ? const Color(0xFF0B1120)
                        : const Color(0xFFFFFFFF),
                    systemNavigationBarIconBrightness: dark
                        ? Brightness.light
                        : Brightness.dark,
                  );

          SystemChrome.setSystemUIOverlayStyle(overlay);
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: overlay,
            child: MaterialApp(
              title: 'AutoCare',
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light,
              darkTheme: AppTheme.dark,
              themeMode: _state.themeMode,
              themeAnimationDuration: const Duration(milliseconds: 280),
              locale: Locale(_state.isArabic ? 'ar' : 'en'),
              supportedLocales: const [Locale('en'), Locale('ar')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              onGenerateRoute: _onGenerateRoute,
            ),
          );
        },
      ),
    );
  }
}

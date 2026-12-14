import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'customer_home_appearance.dart';
export 'customer_home_appearance.dart' show AutoCarePalette;

class AppTheme {
  AppTheme._();

  // "Modern Precision & Peace of Mind" palette
  static const Color navy = Color(0xFF0B1220);
  static const Color navyGradientTop = Color(0xFF133B63);
  static const Color navyElevated = Color(0xFF123254);
  static const Color heroNavyTop = Color(0xFF102E4F);
  static const Color heroNavyBottom = Color(0xFF071A2E);
  static const Color coolGray = Color(0xFFF5F6F8);
  static const Color electricBlue = Color(0xFF8A5A00);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color bodyText = Color(0xFF0F172A);
  static const Color mutedText = Color(0xFF475569);
  static const Color borderSubtle = Color(0xFFE2E8F0);

  // On-navy typography & translucent pill tokens (verified WCAG AA over #102E4F)
  static const Color onNavyPrimary = Color(0xFFFFFFFF);
  static const Color onNavySecondary = Color(0xFFC7D5E5);
  static const Color onNavyMuted = Color(0xFFB8C7DC);
  static const Color heroPillSurface = Color(0x1AFFFFFF); // white @ 10%
  static const Color heroPillBorder = Color(0x29FFFFFF); // white @ 16%

  // Restrained semantic status dots/arcs on navy
  static const Color statusDotInService = Color(0xFF38BDF8);
  static const Color statusDotWaiting = Color(0xFFFBBF24);
  static const Color statusDotCompleted = Color(0xFF34D399);
  static const Color statusDotDelivered = Color(0xFF5EEAD4);
  static const Color statusDotCancelled = Color(0xFFF87171);
  static const Color statusDotPending = Color(0xFFCBD5E1);

  // Restrained semantic light-surface pills (fg / bg / border — verified WCAG AA >= 4.5:1)
  static const Color pillInServiceFg = Color(0xFF8A5A00);
  static const Color pillInServiceBg = Color(0xFFFFF8E6);
  static const Color pillInServiceBorder = Color(0xFFEAD9A4);

  // Safeguard 1: upgraded amber pill fg (#8A3B0C on #FEF3C7 => 6.96:1)
  static const Color pillAmberFg = Color(0xFF8A3B0C);
  static const Color pillAmberBg = Color(0xFFFEF3C7);
  static const Color pillAmberBorder = Color(0xFFFDE68A);

  static const Color pillEmeraldFg = Color(0xFF047857);
  static const Color pillEmeraldBg = Color(0xFFECFDF5);
  static const Color pillEmeraldBorder = Color(0xFFA7F3D0);

  static const Color pillDeliveredFg = Color(0xFF0F766E);
  static const Color pillDeliveredBg = Color(0xFFF0FDFA);
  static const Color pillDeliveredBorder = Color(0xFF99F6E4);

  static const Color pillCancelledFg = Color(0xFFB91C1C);
  static const Color pillCancelledBg = Color(0xFFFEF2F2);
  static const Color pillCancelledBorder = Color(0xFFFECACA);

  // Restrained priority card accent strips (3px top edge)
  static const Color priorityAmberStrip = Color(0xFFD97706);
  static const Color priorityEmeraldStrip = Color(0xFF059669);

  // Subtle vertical navy gradient for Customer Home hero
  static const LinearGradient heroNavyGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: [0.0, 0.55, 1.0],
    colors: [heroNavyTop, navy, heroNavyBottom],
  );

  // Semantic state colors (backwards-compatible tokens)
  static const Color pausedAmber = pillAmberFg;
  static const Color pausedAmberLight = statusDotWaiting;
  static const Color pausedAmberBg = pillAmberBg;
  static const Color cancelledSlate = Color(0xFF6B7785);
  static const Color cancelledRed = pillCancelledFg;
  static const Color cancelledRedBg = pillCancelledBg;

  // Geometric sans-serif preference with local system fallbacks (no remote fetch)
  static const List<String> fontFallback = ['Outfit', 'Cairo', 'Roboto'];

  // Soft layered ambient elevation shadows for crisp white cards
  static const List<BoxShadow> cardShadows = [
    BoxShadow(color: Color(0x080A2540), blurRadius: 3, offset: Offset(0, 1)),
    BoxShadow(
      color: Color(0x0F0A2540),
      blurRadius: 16,
      spreadRadius: -2,
      offset: Offset(0, 6),
    ),
  ];

  // Subtle vertical gradient for the primary CTA button
  static const LinearGradient primaryCtaGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [navyGradientTop, navy],
  );

  static const List<BoxShadow> primaryCtaShadows = [
    BoxShadow(
      color: Color(0x240A2540),
      blurRadius: 12,
      spreadRadius: -2,
      offset: Offset(0, 5),
    ),
  ];

  static const figures = [FontFeature.tabularFigures()];
  static BoxDecoration get panel => BoxDecoration(
    color: surface,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: borderSubtle),
    boxShadow: cardShadows,
  );

  // Backwards-compatible aliases
  static const Color background = coolGray;
  static const Color primaryColor = navy;
  static const Color accentColor = electricBlue;
  static const Color secondaryBlue = navy;

  static ThemeData get darkTheme =>
      AutoCarePalette.goldHomeTheme(AutoCarePalette.nightTheme(lightTheme));
  static ThemeData get lightTheme {
    final base = _base;
    TextStyle? figuresFor(TextStyle? style) =>
        style?.copyWith(fontFeatures: figures);
    final t = base.textTheme;
    return AutoCarePalette.goldHomeTheme(
      base.copyWith(
        textTheme: t.copyWith(
          bodySmall: figuresFor(t.bodySmall),
          bodyMedium: figuresFor(t.bodyMedium),
          bodyLarge: figuresFor(t.bodyLarge),
          titleLarge: figuresFor(t.titleLarge),
          titleMedium: figuresFor(t.titleMedium),
          titleSmall: figuresFor(t.titleSmall),
          labelLarge: figuresFor(t.labelLarge),
          labelMedium: figuresFor(t.labelMedium),
          labelSmall: figuresFor(t.labelSmall),
          headlineSmall: figuresFor(t.headlineSmall),
          headlineMedium: figuresFor(t.headlineMedium),
          headlineLarge: figuresFor(t.headlineLarge),
        ),
      ),
    );
  }

  static ThemeData get _base {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: navy,
      primary: AutoCarePalette.bronze,
      secondary: electricBlue,
      surface: surface,
      onSurface: bodyText,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Outfit',
      fontFamilyFallback: const ['Cairo'],
      colorScheme: colorScheme,
      scaffoldBackgroundColor: coolGray,
      appBarTheme: const AppBarTheme(
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        backgroundColor: coolGray,
        foregroundColor: navy,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: navy,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          fontFamilyFallback: fontFallback,
        ),
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          color: bodyText,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
          height: 1.15,
          fontFamilyFallback: fontFallback,
        ),
        headlineSmall: TextStyle(
          color: bodyText,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          fontFamilyFallback: fontFallback,
        ),
        titleMedium: TextStyle(
          color: bodyText,
          fontWeight: FontWeight.w600,
          fontFamilyFallback: fontFallback,
        ),
        bodyMedium: TextStyle(
          color: bodyText,
          height: 1.4,
          fontFamilyFallback: fontFallback,
        ),
        bodySmall: TextStyle(
          color: mutedText,
          height: 1.35,
          fontFamilyFallback: fontFallback,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: borderSubtle),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AutoCarePalette.champagne,
          foregroundColor: navy,
          minimumSize: const Size(double.infinity, 50),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            fontFamilyFallback: fontFallback,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: navy,
          minimumSize: const Size(48, 48),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontFamilyFallback: fontFallback,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: electricBlue.withValues(alpha: 0.14),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: mutedText.withValues(alpha: 0.45),
              fontFamilyFallback: fontFallback,
            );
          }
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: navy,
              fontFamilyFallback: fontFallback,
            );
          }
          return const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: mutedText,
            fontFamilyFallback: fontFallback,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return IconThemeData(color: mutedText.withValues(alpha: 0.4));
          }
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: navy);
          }
          return const IconThemeData(color: mutedText);
        }),
      ),
    );
  }
}

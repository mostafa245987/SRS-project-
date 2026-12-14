import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

import 'app_theme.dart';

typedef CustomerHomeAppearance = AutoCarePalette;

class AutoCarePalette extends ThemeExtension<AutoCarePalette> {
  const AutoCarePalette({required this.isDark, this.isGoldHome = true});

  final bool isDark;
  final bool isGoldHome;

  static const highlight = Color(0xFFF1C40F);
  Color get ring => isDark ? champagne : const Color(0xFFB07D18);
  static const champagne = Color(0xFFD4AF37);
  static const bronze = Color(0xFF8A5A00);
  static const midnight = Color(0xFF0B1220);
  static const goldDarkSurface = Color(0xFF141F33);
  static const goldLightCanvas = Color(0xFFF5F6F8);

  static const light = AutoCarePalette(isDark: false);
  static const dark = AutoCarePalette(isDark: true);
  static const night = Color(0xFF0B1220);
  static const nightSurface = Color(0xFF141F33);
  static const nightInset = Color(0xFF26354D);
  static const nightText = Color(0xFFF8FAFC);
  static const nightMuted = Color(0xFF9FB0C7);
  static const nightCyan = Color(0xFFD4AF37);

  static AutoCarePalette of(BuildContext context) =>
      Theme.of(context).extension<AutoCarePalette>() ?? light;

  Color get surface =>
      isDark ? (isGoldHome ? goldDarkSurface : nightSurface) : AppTheme.surface;
  Color get inset => isDark
      ? (isGoldHome ? const Color(0xFF26354D) : nightInset)
      : AppTheme.coolGray;
  Color get border => isGoldHome
      ? (isDark ? const Color(0xFF26354D) : const Color(0xFFE2E8F0))
      : (isDark ? const Color(0xFF283D56) : AppTheme.borderSubtle);
  Color get accent => isGoldHome
      ? (isDark ? champagne : bronze)
      : (isDark ? nightCyan : AppTheme.navy);
  Color get activeMarker => ring;
  Color get text => isDark ? nightText : AppTheme.bodyText;
  Color get muted => isDark ? nightMuted : AppTheme.mutedText;
  Color get inactiveMarker =>
      isDark ? const Color(0xFF829BB6) : AppTheme.borderSubtle;
  Color get cancelledMarker =>
      isDark ? inactiveMarker : AppTheme.cancelledSlate;
  Color get warning => isDark ? const Color(0xFFE67E22) : AppTheme.pausedAmber;
  Color get warningSurface =>
      isDark ? const Color(0xFF302518) : AppTheme.pausedAmberBg;
  Color get error => isDark ? const Color(0xFFFFA7AD) : AppTheme.cancelledRed;
  Color get errorSurface =>
      isDark ? const Color(0xFF321D2B) : AppTheme.cancelledRedBg;
  Color get accentWash =>
      isDark ? nightInset : AppTheme.navy.withValues(alpha: 0.08);
  List<BoxShadow> get cardShadows => isDark ? const [] : AppTheme.cardShadows;
  List<BoxShadow> get ctaShadows =>
      isDark ? const [] : AppTheme.primaryCtaShadows;
  Color? get ctaForeground => isGoldHome ? midnight : (isDark ? night : null);

  LinearGradient get heroGradient => isGoldHome
      ? const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF17263A), midnight, Color(0xFF080F18)],
          stops: [0, 0.64, 1],
        )
      : isDark
      ? const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF142943), Color(0xFF0D1C31), Color(0xFF0A1425)],
          stops: [0, 0.55, 1],
        )
      : AppTheme.heroNavyGradient;

  LinearGradient get ctaGradient => isGoldHome
      ? const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF1C40F), champagne],
        )
      : isDark
      ? const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [nightCyan, Color(0xFFF1C40F)],
        )
      : AppTheme.primaryCtaGradient;

  Color get electricBlue => isDark ? nightCyan : AppTheme.electricBlue;
  Color get actionFill =>
      isGoldHome ? champagne : (isDark ? nightCyan : AppTheme.navy);
  Color get onAction => isGoldHome ? midnight : (isDark ? night : Colors.white);
  Color get errorFill =>
      isDark ? const Color(0xFF752B3B) : AppTheme.cancelledRed;
  Color get inServiceFg => accent;
  Color get inServiceBg =>
      isDark ? const Color(0xFF302A19) : AppTheme.pillInServiceBg;
  Color get inServiceBorder =>
      isDark ? const Color(0xFF695926) : AppTheme.pillInServiceBorder;
  Color get amberFg => isDark ? warning : AppTheme.pillAmberFg;
  Color get amberBg => isDark ? warningSurface : AppTheme.pillAmberBg;
  Color get amberBorder =>
      isDark ? const Color(0xFF6C512D) : AppTheme.pillAmberBorder;
  Color get emeraldFg =>
      isDark ? const Color(0xFF2ECC71) : AppTheme.pillEmeraldFg;
  Color get emeraldBg =>
      isDark ? const Color(0xFF17372E) : AppTheme.pillEmeraldBg;
  Color get emeraldBorder =>
      isDark ? const Color(0xFF3E6859) : AppTheme.pillEmeraldBorder;
  Color get deliveredFg =>
      isDark ? const Color(0xFF99E9E2) : AppTheme.pillDeliveredFg;
  Color get deliveredBg =>
      isDark ? const Color(0xFF17353A) : AppTheme.pillDeliveredBg;
  Color get cancelledBorder =>
      isDark ? const Color(0xFF693C4A) : AppTheme.pillCancelledBorder;
  Color get invoiceSuccessBg => isDark ? emeraldBg : const Color(0xFFEAF7EE);
  Color get invoiceSuccessBorder =>
      isDark ? emeraldBorder : const Color(0xFFB7E4C7);
  Color get invoiceSuccessFg => isDark ? emeraldFg : const Color(0xFF1B4332);
  Color get invoiceErrorBg => isDark ? errorSurface : const Color(0xFFFEEFEF);
  Color get invoiceErrorBorder =>
      isDark ? cancelledBorder : const Color(0xFFF5C2C7);
  Color get invoiceErrorFg => isDark ? error : const Color(0xFF842029);
  Color get invoiceDueBg => isDark ? warningSurface : const Color(0xFFFFF4E5);
  Color get invoiceDueFg => isDark ? warning : const Color(0xFF9A5B13);
  Color get loginWash => isDark ? nightInset : const Color(0xFFE2EDF9);
  Color get canvas => isGoldHome
      ? (isDark ? midnight : goldLightCanvas)
      : (isDark ? night : AppTheme.coolGray);

  // Keep the same tokens on pushed routes and sheets.
  static ThemeData goldHomeTheme(ThemeData base) {
    final palette = AutoCarePalette(
      isDark: base.brightness == Brightness.dark,
      isGoldHome: true,
    );
    final extensions = [
      ...base.extensions.values.where((item) => item is! AutoCarePalette),
      palette,
    ];
    final nav = base.navigationBarTheme;
    final selectedFill = palette.isDark
        ? const Color(0xFF36302A)
        : const Color(0xFFF8EDD4);
    final selected = palette.accent;
    return base.copyWith(
      extensions: extensions,
      scaffoldBackgroundColor: palette.canvas,
      appBarTheme: base.appBarTheme.copyWith(backgroundColor: palette.canvas),
      navigationBarTheme: nav.copyWith(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: selectedFill,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) =>
              nav.iconTheme
                  ?.resolve(states)
                  ?.copyWith(
                    color: states.contains(WidgetState.selected)
                        ? selected
                        : palette.muted,
                  ) ??
              IconThemeData(
                color: states.contains(WidgetState.selected)
                    ? selected
                    : palette.muted,
                size: 22,
              ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            color: states.contains(WidgetState.selected)
                ? selected
                : palette.muted,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            fontSize: 11,
          ),
        ),
      ),
    );
  }

  BoxDecoration get panel => BoxDecoration(
    color: surface,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: border),
    boxShadow: cardShadows,
  );

  static ThemeData nightTheme(ThemeData base) {
    final colors =
        ColorScheme.fromSeed(
          seedColor: nightCyan,
          brightness: Brightness.dark,
        ).copyWith(
          primary: nightCyan,
          onPrimary: night,
          surface: nightSurface,
          onSurface: nightText,
          onSurfaceVariant: nightMuted,
          secondaryContainer: nightInset,
          onSecondaryContainer: nightCyan,
        );
    final text = base.textTheme.apply(
      bodyColor: nightText,
      displayColor: nightText,
    );
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Outfit',
      fontFamilyFallback: const ['Cairo'],
      colorScheme: colors,
      scaffoldBackgroundColor: night,
      textTheme: text.copyWith(
        bodySmall: text.bodySmall?.copyWith(color: nightMuted),
      ),
      extensions: [...base.extensions.values, dark],
      cardTheme: base.cardTheme.copyWith(
        color: nightSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: dark.border),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: base.filledButtonTheme.style?.copyWith(
          backgroundColor: const WidgetStatePropertyAll(nightCyan),
          foregroundColor: const WidgetStatePropertyAll(night),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: base.textButtonTheme.style?.copyWith(
          foregroundColor: const WidgetStatePropertyAll(nightCyan),
        ),
      ),
      appBarTheme: base.appBarTheme.copyWith(
        systemOverlayStyle: SystemUiOverlayStyle.light,
        backgroundColor: night,
        foregroundColor: nightText,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: base.appBarTheme.titleTextStyle?.copyWith(
          color: nightText,
        ),
      ),
      dialogTheme: base.dialogTheme.copyWith(
        backgroundColor: nightSurface,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: base.bottomSheetTheme.copyWith(
        backgroundColor: nightSurface,
        modalBackgroundColor: nightSurface,
        surfaceTintColor: Colors.transparent,
      ),
      snackBarTheme: base.snackBarTheme.copyWith(
        backgroundColor: nightInset,
        contentTextStyle: TextStyle(color: nightText),
        actionTextColor: nightCyan,
      ),
      dividerColor: dark.border,
      navigationBarTheme: base.navigationBarTheme.copyWith(
        backgroundColor: nightSurface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: nightInset,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.disabled)
                ? const Color(0xFF829BB6)
                : states.contains(WidgetState.selected)
                ? nightCyan
                : nightMuted,
            size: 22,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            color: states.contains(WidgetState.selected)
                ? nightCyan
                : nightMuted,
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  @override
  AutoCarePalette copyWith({bool? isDark, bool? isGoldHome}) => AutoCarePalette(
    isDark: isDark ?? this.isDark,
    isGoldHome: isGoldHome ?? this.isGoldHome,
  );

  @override
  AutoCarePalette lerp(covariant AutoCarePalette? other, double t) =>
      other != null && t >= 0.5 ? other : this;
}

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences_android/shared_preferences_android.dart';

@immutable
class UiPreferences {
  const UiPreferences({this.dark = true, this.arabic = false});
  final bool dark, arabic;
  static const _key = 'autocare.ui.v1';
  static const _options = SharedPreferencesAsyncAndroidOptions();
  String get encoded => '${dark ? 'dark' : 'light'}-${arabic ? 'ar' : 'en'}';
  factory UiPreferences.decode(String? raw) => switch (raw) {
    'light-ar' => const UiPreferences(dark: false, arabic: true),
    'dark-ar' => const UiPreferences(arabic: true),
    'light-en' => const UiPreferences(dark: false),
    _ => const UiPreferences(),
  };
  static bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static Future<UiPreferences> load() async {
    if (_supported) {
      try {
        return UiPreferences.decode(
          await SharedPreferencesAsyncAndroid().getString(_key, _options),
        );
      } on Exception {
        return const UiPreferences();
      }
    }
    return const UiPreferences();
  }

  Future<void> save() async {
    if (!_supported) return;
    try {
      await SharedPreferencesAsyncAndroid().setString(_key, encoded, _options);
    } on Exception {
      debugPrint('Appearance preferences unavailable.');
    }
  }
}

class AppearanceScope extends InheritedWidget {
  const AppearanceScope({
    super.key,
    required this.isDark,
    required this.toggle,
    this.arabic = false,
    this.language,
    required super.child,
  });
  final bool isDark, arabic;
  final VoidCallback toggle;
  final VoidCallback? language;
  static AppearanceScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppearanceScope>();
  @override
  bool updateShouldNotify(AppearanceScope oldWidget) =>
      isDark != oldWidget.isDark || arabic != oldWidget.arabic;
}

class AppearanceButton extends StatelessWidget {
  const AppearanceButton({super.key});
  @override
  Widget build(BuildContext context) {
    final a = AppearanceScope.maybeOf(context);
    if (a == null) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (a.language != null)
          IconButton(
            key: const Key('language_button'),
            tooltip: a.arabic ? 'English' : 'العربية',
            icon: Text(
              a.arabic ? 'EN' : 'ع',
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            onPressed: a.language,
          ),
        IconButton(
          key: const Key('app_appearance_button'),
          tooltip: a.arabic
              ? (a.isDark ? 'الوضع الفاتح' : 'الوضع الداكن')
              : (a.isDark ? 'Use light theme' : 'Use dark theme'),
          isSelected: a.isDark,
          icon: const Icon(Icons.dark_mode_outlined),
          selectedIcon: const Icon(Icons.light_mode_outlined),
          onPressed: a.toggle,
        ),
      ],
    );
  }
}

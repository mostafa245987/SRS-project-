import 'package:flutter/foundation.dart';

/// Explicit mode boundary separating live MySQL-backed API requests from
/// offline mock Demo Mode.
enum AppMode { live, demo }

class ApiConfig {
  ApiConfig._();

  /// Local development API URL. Uses `127.0.0.1:3000` (with `adb reverse
  /// tcp:3000 tcp:3000` for Android Emulator) so the API stays localhost-only.
  /// Override via `--dart-define=API_BASE_URL=...` if needed.
  static const String _configuredUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:3000',
  );

  /// Configured service center UTC offset in minutes (default: +120 = UTC+02:00,
  /// Cairo). All advisor ETA entry and customer pickup display use this fixed
  /// workshop time zone rather than the user's device time zone.
  static const int serviceCenterUtcOffsetMinutes = int.fromEnvironment(
    'SERVICE_CENTER_UTC_OFFSET_MINUTES',
    defaultValue: 120,
  );

  static const Duration serviceCenterUtcOffset = Duration(
    minutes: serviceCenterUtcOffsetMinutes,
  );

  static String get serviceCenterTimeZoneLabel {
    final sign = serviceCenterUtcOffsetMinutes >= 0 ? '+' : '-';
    final absMin = serviceCenterUtcOffsetMinutes.abs();
    final hh = (absMin ~/ 60).toString().padLeft(2, '0');
    final mm = (absMin % 60).toString().padLeft(2, '0');
    return 'UTC$sign$hh:$mm';
  }

  static String get baseUrl =>
      validateOrigin(_configuredUrl, debug: kDebugMode);

  /// The public API origin is the only remote setting bundled with the app.
  @visibleForTesting
  static String validateOrigin(String value, {required bool debug}) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        value != value.trim() ||
        value.contains(r'\') ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.authority.contains('@') ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        uri.port < 1 ||
        uri.port > 65535 ||
        (uri.scheme != 'https' && !(debug && uri.scheme == 'http'))) {
      throw StateError('Set API_BASE_URL to a valid HTTPS origin.');
    }
    return uri.origin;
  }
}

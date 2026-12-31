import 'package:flutter/foundation.dart';

/// Connection settings for the AutoCare API (Express + MySQL) and the
/// trained engine/OBD models that the API serves.
///
/// The base URL comes from `--dart-define=API_BASE_URL=...`. The default is the
/// hosted AutoCare API on Railway. For a local server, pass
/// `--dart-define=API_BASE_URL=http://127.0.0.1:3000` and run
/// `adb reverse tcp:3000 tcp:3000` on the Android emulator.
class ApiConfig {
  ApiConfig._();

  static const String defaultBaseUrl =
      'https://api-production-7d6dbdc2.up.railway.app';

  static const String _configuredUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: defaultBaseUrl,
  );

  /// Workshop time zone used for pickup estimates and appointment times.
  static const int serviceCenterUtcOffsetMinutes = int.fromEnvironment(
    'SERVICE_CENTER_UTC_OFFSET_MINUTES',
    defaultValue: 120,
  );

  static const Duration serviceCenterUtcOffset = Duration(
    minutes: serviceCenterUtcOffsetMinutes,
  );

  static const bool engineDiagnosticsDemo = bool.fromEnvironment(
    'ENGINE_DIAGNOSTICS_DEMO',
  );

  static const bool hostedDiagnosticsDemo = bool.fromEnvironment(
    'HOSTED_DIAGNOSTICS_DEMO',
  );

  static String? _cachedOrigin;

  static String get baseUrl {
    if (_cachedOrigin != null) return _cachedOrigin!;
    final uri = Uri.tryParse(_configuredUrl.trim());
    if (uri == null || !uri.hasAuthority || uri.host.isEmpty) {
      _cachedOrigin = defaultBaseUrl;
    } else {
      // Keep scheme, host and port only. Drop any path, query or fragment.
      final port = uri.hasPort ? ':${uri.port}' : '';
      _cachedOrigin = '${uri.scheme}://${uri.host}$port';
    }
    return _cachedOrigin!;
  }

  /// Cleartext HTTP is allowed only for a loopback server on debug builds.
  static bool get isLocal =>
      const {'127.0.0.1', 'localhost', '::1', '10.0.2.2'}.contains(
        Uri.tryParse(baseUrl)?.host,
      );

  static String get connectionLabel {
    final host = Uri.tryParse(baseUrl)?.host ?? 'server';
    return isLocal && !kReleaseMode ? '$host (local)' : host;
  }
}

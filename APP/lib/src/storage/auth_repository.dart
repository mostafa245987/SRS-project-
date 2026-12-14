import 'dart:convert';
import 'package:http/http.dart' as http;
import '../utils/app_enums.dart';
import 'api_config.dart';

class AuthException implements Exception {
  const AuthException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class AuthSession {
  const AuthSession({
    required this.token,
    required this.userId,
    required this.username,
    required this.role,
    required this.fullName,
  });

  final String token;
  final int userId;
  final String username;
  final UserRole role;
  final String fullName;
}

/// Phase 1 authentication repository using strictly IN-MEMORY session storage.
/// Bearer tokens are never written to shared_preferences; after an app restart
/// the user signs in again.
class AuthRepository {
  AuthRepository({
    http.Client? client,
    this.baseUrl,
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final String? baseUrl;
  AuthSession? _currentSession;
  int _sessionGeneration = 0;

  AuthSession? get currentSession => _currentSession;
  int get sessionGeneration => _sessionGeneration;

  bool isSessionActive(int generation, int userId) {
    return _sessionGeneration == generation &&
        _currentSession?.userId == userId;
  }

  String get _resolvedBaseUrl => baseUrl ?? ApiConfig.baseUrl;

  Future<AuthSession> login({
    required String username,
    required String password,
  }) async {
    final uri = Uri.parse('$_resolvedBaseUrl/api/v1/auth/login');
    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'username': username.trim(),
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const AuthException(
        'Unable to reach the local AutoCare server. Ensure SERVER is running and adb reverse is active.',
      );
    }

    final Map<String, dynamic> body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw AuthException(
        'Unexpected server response (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    if (response.statusCode != 200) {
      throw AuthException(
        (body['error'] as String?) ?? 'Sign in failed.',
        statusCode: response.statusCode,
      );
    }

    final user = body['user'] as Map<String, dynamic>;
    final roleStr = user['role'] as String;
    final role = UserRole.values.firstWhere(
      (r) => r.dbValue == roleStr,
      orElse: () => UserRole.customer,
    );

    final session = AuthSession(
      token: body['token'] as String,
      userId: (user['userId'] as num).toInt(),
      username: user['username'] as String,
      role: role,
      fullName: (user['fullName'] as String?) ?? (user['username'] as String),
    );
    _sessionGeneration++;
    _currentSession = session;
    return session;
  }

  void logout() {
    _sessionGeneration++;
    _currentSession = null;
  }
}

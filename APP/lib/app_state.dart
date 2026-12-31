import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api/api_config.dart';
import 'api/drivecare_api.dart';
import 'api/models.dart';
import 'api/symptom_demo.dart';
import 'data/demo_order.dart';
import 'data/vehicle_health.dart';

/// App-wide state. Holds the signed-in role session and the live data from the
/// AutoCare API.
///
/// Two guards keep async work safe:
/// * [sessionGeneration] changes on every login, logout and Demo Mode switch.
/// * [conversationGeneration] changes on every vehicle switch and New Chat.
class AppState extends ChangeNotifier {
  AppState({DriveCareApi? api}) : api = api ?? DriveCareApi() {
    _restoreVehicleHealth();
  }

  final DriveCareApi api;

  /// Key for the saved health readings. They are device-local: the server has
  /// no column for fuel, battery or tyre pressure.
  static const String healthStoreKey = 'vehicle_health_v1';

  ThemeMode _themeMode = ThemeMode.dark;
  bool _isArabic = false;
  bool _isAuthenticated = false;
  String _displayName = 'Alex';
  bool _rememberMe = true;

  AuthSession? _session;
  int _sessionGeneration = 0;
  int _conversationGeneration = 0;
  int _requestGeneration = 0;
  UserRole _demoRole = UserRole.customer;
  bool _loading = false;
  bool _demoMode = false;
  String? _lastError;

  HomeSnapshot? _home;
  Vehicle? _activeVehicle;
  List<Vehicle> _vehicles = const [];
  List<Appointment> _appointments = const [];
  List<ServiceType> _serviceTypes = const [];
  List<AppNotification> _notifications = const [];
  List<HistoryVisit> _history = const [];
  Map<int, VehicleHealth> _healthByVehicle = {};
  String _currency = 'EGP';

  // ── UI preferences ────────────────────────────────────────────────────────

  ThemeMode get themeMode => _themeMode;
  bool get isDark => _themeMode == ThemeMode.dark;
  bool get isArabic => _isArabic;
  bool get isAuthenticated => _isAuthenticated;
  String get displayName => _displayName;
  bool get rememberMe => _rememberMe;

  void toggleTheme() {
    _themeMode = _themeMode == ThemeMode.dark
        ? ThemeMode.light
        : ThemeMode.dark;
    notifyListeners();
  }

  void setTheme(ThemeMode mode) {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
  }

  void toggleLanguage() {
    _isArabic = !_isArabic;
    notifyListeners();
  }

  void setArabic(bool value) {
    if (_isArabic == value) return;
    _isArabic = value;
    notifyListeners();
  }

  void setRememberMe(bool value) {
    _rememberMe = value;
    notifyListeners();
  }

  // ── Session ──────────────────────────────────────────────────────────────

  AuthSession? get session => _session;
  UserRole get role =>
      _demoMode ? _demoRole : (_session?.role ?? UserRole.customer);
  UserRole get demoRole => _demoRole;
  bool get loading => _loading;
  String? get lastError => _lastError;
  int get sessionGeneration => _sessionGeneration;
  int get conversationGeneration => _conversationGeneration;

  /// Changes on every session and role switch. Screens compare it before a
  /// late reply changes the UI.
  int get requestGeneration => _requestGeneration;

  /// True only in the isolated offline demo. Demo mode sends no requests.
  bool get isDemo => _demoMode;
  bool get offlineDemo => _demoMode;

  /// True when the app shows data from the AutoCare server.
  bool get isLive => _session != null && !_demoMode;

  /// Stale async replies must check this before they change anything.
  bool isSessionActive(int generation) =>
      generation == _sessionGeneration && _isAuthenticated;

  HomeSnapshot? get home => _home;
  Vehicle? get vehicle => _activeVehicle ?? _home?.vehicle;
  ActiveOrder? get activeOrder =>
      _home?.activeOrder ?? (_demoMode ? DemoOrderData.activeOrder : null);
  Appointment? get upcomingAppointment => _home?.upcomingAppointment;
  List<Vehicle> get vehicles =>
      _demoMode ? DemoOrderData.vehicles : _vehicles;
  List<Appointment> get appointments => _appointments;
  List<ServiceType> get serviceTypes => _serviceTypes;
  List<AppNotification> get notifications => _notifications;
  List<HistoryVisit> get history => _history;
  String get currency => _currency;
  int get unreadNotifications =>
      _notifications.where((item) => !item.isRead).length;
  String get connectionLabel => ApiConfig.connectionLabel;

  // ── Vehicle health readings ───────────────────────────────────────────────

  /// Saved readings for this device, or the demo defaults.
  VehicleHealth healthFor(Vehicle? value) => value == null
      ? VehicleHealth.defaults
      : (_healthByVehicle[value.vehicleId] ?? VehicleHealth.defaults);

  /// Saves the readings and recalculates the score from them.
  Future<void> saveVehicleHealth(int vehicleId, VehicleHealth value) async {
    _healthByVehicle = {
      ..._healthByVehicle,
      vehicleId: value.clamped(),
    };
    notifyListeners();
    await _persistVehicleHealth();
  }

  Future<void> _persistVehicleHealth() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        healthStoreKey,
        jsonEncode({
          for (final entry in _healthByVehicle.entries)
            '${entry.key}': entry.value.toJson(),
        }),
      );
    } catch (_) {
      // The readings stay in memory when storage is not available.
    }
  }

  Future<void> _restoreVehicleHealth() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(healthStoreKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final restored = <int, VehicleHealth>{};
      decoded.forEach((key, value) {
        final id = int.tryParse('$key');
        if (id == null || value is! Map) return;
        restored[id] = VehicleHealth.fromJson(value.cast<String, dynamic>());
      });
      if (restored.isEmpty) return;
      _healthByVehicle = restored;
      notifyListeners();
    } catch (_) {
      // Ignore unreadable saved readings.
    }
  }

  /// Switches the vehicle for chat and dashboard. Starts a new conversation.
  void selectVehicle(Vehicle value) {
    if (vehicle?.vehicleId == value.vehicleId) return;
    _activeVehicle = value;
    _conversationGeneration++;
    notifyListeners();
  }

  /// Starts a new chat conversation and returns its generation.
  int startNewChat() {
    _conversationGeneration++;
    notifyListeners();
    return _conversationGeneration;
  }

  /// Signs in with a database account. Returns an error message, or null on
  /// success. A server failure never opens Demo Mode.
  Future<String?> signInWithCredentials({
    required String username,
    required String password,
  }) async {
    final generation = ++_sessionGeneration;
    _conversationGeneration++;
    _requestGeneration++;
    _loading = true;
    _lastError = null;
    _demoMode = false;
    notifyListeners();

    try {
      final session = await api.login(username: username, password: password);
      if (generation != _sessionGeneration) return null;
      _session = session;
      _displayName = session.fullName;
      _isAuthenticated = true;
      _loading = false;
      notifyListeners();
      await refreshAll(generation: generation);
      return null;
    } on ApiException catch (error) {
      if (generation != _sessionGeneration) return null;
      api.clearSession();
      _session = null;
      _isAuthenticated = false;
      _demoMode = false;
      _home = null;
      _vehicles = const [];
      _loading = false;
      _lastError = error.message;
      notifyListeners();
      return error.message;
    }
  }

  /// Activates an owner account with the one-time code from the service center.
  Future<String?> activateAccount({
    required String code,
    required String username,
    required String password,
  }) async {
    _loading = true;
    _lastError = null;
    notifyListeners();
    try {
      await api.activateAccount(
        code: code,
        username: username,
        password: password,
      );
      _loading = false;
      notifyListeners();
      return null;
    } on ApiException catch (error) {
      _loading = false;
      _lastError = error.message;
      notifyListeners();
      return error.message;
    }
  }

  /// Enters the isolated offline demo. No request is made while it is active.
  void enterDemoMode({UserRole role = UserRole.customer}) {
    _sessionGeneration++;
    _conversationGeneration++;
    _requestGeneration++;
    api.clearSession();
    _session = null;
    _demoMode = true;
    _demoRole = role;
    _isAuthenticated = true;
    _displayName = _demoName(role);
    _lastError = null;
    _loading = false;
    _notifications = const [];
    _history = const [];
    _appointments = const [];
    _serviceTypes = const [];
    if (role == UserRole.customer) {
      _home = const HomeSnapshot(vehicle: DemoOrderData.primaryVehicle);
      _activeVehicle = DemoOrderData.primaryVehicle;
      _vehicles = DemoOrderData.vehicles;
    } else {
      _home = null;
      _activeVehicle = null;
      _vehicles = const [];
    }
    notifyListeners();
  }

  /// Switches the offline demo to another persona. Still zero network calls.
  void switchDemoRole(UserRole role) {
    if (!_demoMode) return;
    if (_demoRole == role) return;
    enterDemoMode(role: role);
  }

  static String _demoName(UserRole role) => switch (role) {
    UserRole.technician => 'Omar Samir',
    UserRole.serviceAdvisor => 'Mona Adel',
    UserRole.admin => 'Demo Admin',
    UserRole.customer => 'Demo Driver',
  };

  Future<void> refreshAll({int? generation}) async {
    final request = generation ?? _sessionGeneration;
    if (!isLive || request != _sessionGeneration) return;
    _loading = true;
    _lastError = null;
    notifyListeners();

    try {
      if (role == UserRole.customer) {
        _home = await api.customerHome();
        if (request != _sessionGeneration) return;
        _vehicles = await api.customerVehicles();
        if (request != _sessionGeneration) return;
        _home = _home?.copyWith(vehicles: _vehicles);
        _activeVehicle ??= _home?.vehicle;
        try {
          _appointments = await api.appointments();
        } catch (_) {}
        try {
          final catalogue = await api.serviceTypes();
          _serviceTypes = catalogue.types;
          _currency = catalogue.currency;
        } catch (_) {}
        try {
          _notifications = await api.notifications();
        } catch (_) {}
        await _loadHistory();
      }
    } on ApiException catch (error) {
      if (request != _sessionGeneration) return;
      _lastError = error.message;
    } catch (_) {
      if (request != _sessionGeneration) return;
      _lastError = 'Some data could not be loaded.';
    } finally {
      if (request == _sessionGeneration) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> _loadHistory() async {
    final id =
        _home?.vehicle?.vehicleId ??
        (_vehicles.isEmpty ? null : _vehicles.first.vehicleId);
    if (id == null) {
      _history = const [];
      return;
    }
    try {
      _history = await api.vehicleHistory(id);
    } catch (_) {
      _history = const [];
    }
  }

  Future<void> refreshHome() async {
    if (!isLive || role != UserRole.customer) return;
    try {
      _home = await api.customerHome();
      _notifications = await api.notifications();
      notifyListeners();
    } catch (_) {
      // Keep the last good snapshot.
    }
  }

  /// Books a service appointment. Demo Mode never books.
  Future<String?> bookService({
    required int vehicleId,
    required DateTime when,
    required String description,
    required List<int> serviceTypeIds,
  }) async {
    if (!isLive) return null;
    _loading = true;
    notifyListeners();
    try {
      await api.bookAppointment(
        vehicleId: vehicleId,
        whenUtc: when,
        problemDescription: description,
        serviceTypeIds: serviceTypeIds,
      );
      _appointments = await api.appointments();
      _home = await api.customerHome();
      _loading = false;
      notifyListeners();
      return null;
    } on ApiException catch (error) {
      _loading = false;
      notifyListeners();
      return error.message;
    }
  }

  /// Sends one symptom message. Demo Mode uses local fixtures only.
  Future<ChatReply> askAutoCare({
    required String message,
    required List<Map<String, String>> history,
  }) {
    if (!isLive) {
      return Future.value(
        demoChatReply(
          message: message,
          history: history,
          arabic: _isArabic,
        ),
      );
    }
    return api.askAutoCare(
      language: _isArabic ? 'ar' : 'en',
      message: message,
      vehicleId: vehicle?.vehicleId,
      history: history,
    );
  }

  /// Loads customer-safe order details. Demo Mode returns local fixtures.
  Future<CustomerOrderDetails> loadOrderDetails(int serviceOrderId) async {
    if (!isLive) {
      return DemoOrderData.orderDetails;
    }
    return api.fetchOrderDetails(serviceOrderId);
  }

  Future<void> markNotificationRead(int id) async {
    if (!isLive) return;
    try {
      await api.markNotificationRead(id);
      _notifications = _notifications
          .map(
            (item) => item.notificationId == id
                ? AppNotification(
                    notificationId: item.notificationId,
                    title: item.title,
                    body: item.body,
                    isRead: true,
                    createdAtIso: item.createdAtIso,
                    type: item.type,
                  )
                : item,
          )
          .toList();
      notifyListeners();
    } catch (_) {
      // Non-critical: leave the badge as it is.
    }
  }

  /// Local sign-in used by the splash, OTP and biometric demo screens.
  void signIn({String? name}) {
    _sessionGeneration++;
    _conversationGeneration++;
    if (name != null && name.trim().isNotEmpty) {
      _displayName = name.trim();
    }
    _isAuthenticated = true;
    notifyListeners();
  }

  void signOut() {
    _sessionGeneration++;
    _conversationGeneration++;
    _requestGeneration++;
    api.clearSession();
    _session = null;
    _demoMode = false;
    _isAuthenticated = false;
    _home = null;
    _activeVehicle = null;
    _vehicles = const [];
    _appointments = const [];
    _serviceTypes = const [];
    _notifications = const [];
    _history = const [];
    _lastError = null;
    _loading = false;
    notifyListeners();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this widget.');
    return scope!.notifier!;
  }
}

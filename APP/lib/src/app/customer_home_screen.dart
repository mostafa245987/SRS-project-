import '../styles/strings.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../components/change_feedback.dart';
import '../components/service_progress_ring.dart';
import '../components/status_badge.dart';
import '../components/vehicle_visual_card.dart';
import '../components/workshop_customer_widgets.dart';
import '../storage/api_config.dart';
import '../storage/auth_repository.dart';
import '../storage/mock_customer_home_data.dart';
import '../storage/service_order_repository.dart';
import '../styles/appearance_scope.dart';
import '../styles/customer_home_appearance.dart';
import '../utils/app_enums.dart';
import 'customer_tabs_views.dart';
import 'service_details_screen.dart';

/// AutoCare Customer Home screen — approved "Modern Precision & Peace of Mind"
/// layout. Supports two strictly isolated modes:
/// - [AppMode.demo]: offline mock scenarios behind the Demo control.
/// - [AppMode.live]: backed by the local MySQL REST API; never falls back to
///   mock data on error.
class CustomerHomeScreen extends StatefulWidget {
  const CustomerHomeScreen({
    super.key,
    this.initialScenario = CustomerHomeScenario.activeWithEta,
    this.mode = AppMode.demo,
    this.session,
    this.sessionGeneration = 0,
    this.isSessionActive,
    this.repository,
    this.onSignOut,
    this.onExitDemoMode,
  });

  final CustomerHomeScenario initialScenario;
  final AppMode mode;
  final AuthSession? session;
  final int sessionGeneration;
  final bool Function(int generation, int userId)? isSessionActive;
  final ServiceOrderRepository? repository;
  final VoidCallback? onSignOut;
  final VoidCallback? onExitDemoMode;

  @override
  State<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  late CustomerHomeScenario _scenario;
  CustomerHomeDemoState? _liveState;
  bool _liveLoading = false;
  String? _liveError;
  int _selectedTabIndex = 0;
  bool _darkHome = false;
  int? _historyVehicleId;
  int _historyRequest = 0;
  int _sessionEpoch = 0;
  int _homeRequest = 0;
  final _visited = <int>{0};
  final _refreshes = List<int>.filled(4, 0);

  bool get _isLiveMode => widget.mode == AppMode.live;

  @override
  void initState() {
    super.initState();
    _scenario = widget.initialScenario;
    if (_isLiveMode) {
      _loadLiveHome();
    }
  }

  @override
  void didUpdateWidget(covariant CustomerHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialScenario != widget.initialScenario) {
      _scenario = widget.initialScenario;
    }
    if (oldWidget.mode != widget.mode ||
        oldWidget.sessionGeneration != widget.sessionGeneration ||
        oldWidget.session?.userId != widget.session?.userId ||
        oldWidget.session?.token != widget.session?.token) {
      _sessionEpoch++;
      _homeRequest++;
      _selectedTabIndex = 0;
      _visited
        ..clear()
        ..add(0);
      _historyVehicleId = null;
      _liveState = null;
      _liveError = null;
      _liveLoading = false;
      if (_isLiveMode) _loadLiveHome();
    }
  }

  bool _stillValidSession() {
    if (!mounted) return false;
    final session = widget.session;
    final check = widget.isSessionActive;
    if (session == null || check == null) return true;
    return check(widget.sessionGeneration, session.userId);
  }

  Future<void> _loadLiveHome() async {
    final request = ++_homeRequest;
    final session = widget.session;
    final repo = widget.repository;
    if (session == null || repo == null) {
      setState(() {
        _liveLoading = false;
        _liveError = 'Not signed in.';
      });
      return;
    }

    setState(() {
      _liveLoading = true;
      _liveError = null;
    });

    try {
      final fetched = await repo.fetchCustomerHome(token: session.token);
      if (request != _homeRequest || !_stillValidSession()) return;
      setState(() {
        _liveState = fetched;
        _liveLoading = false;
      });
    } on ApiException catch (e) {
      if (request != _homeRequest || !_stillValidSession()) return;
      setState(() {
        _liveError = e.message;
        _liveLoading = false;
      });
    } catch (_) {
      if (request != _homeRequest || !_stillValidSession()) return;
      setState(() {
        _liveError = 'Unable to load your live service status.';
        _liveLoading = false;
      });
    }
  }

  void _selectScenario(CustomerHomeScenario next) {
    setState(() {
      _scenario = next;
    });
  }

  Future<void> _openNotificationsSheet() async {
    if (widget.session == null || widget.repository == null) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetCtx) => _CustomerNotificationsSheet(
        session: widget.session!,
        repository: widget.repository!,
      ),
    );
  }

  void _openDemoScenarioSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: CustomerHomeAppearance.of(context).surface,
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.tr('Demo Scenarios (Mock Data)'),
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  context.tr(
                    'Switch Customer Home states to preview this pilot pass.',
                  ),
                  style: Theme.of(sheetContext).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                ...CustomerHomeScenario.values.map((item) {
                  final selected = item == _scenario;
                  return ListTile(
                    key: Key('scenario_option_${item.name}'),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    selected: selected,
                    selectedTileColor: CustomerHomeAppearance.of(context)
                        .electricBlue
                        .withValues(alpha: 0.10),
                    leading: Icon(
                      selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: selected
                          ? CustomerHomeAppearance.of(context).accent
                          : CustomerHomeAppearance.of(context).muted,
                    ),
                    title: Text(
                      context.tr(item.label),
                      style: Theme.of(sheetContext).textTheme.bodyMedium
                          ?.copyWith(
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _selectScenario(item);
                    },
                  );
                }),
                if (widget.onExitDemoMode != null) ...[
                  const Divider(height: 24),
                  TextButton.icon(
                    key: const Key('exit_demo_mode_button'),
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      widget.onExitDemoMode!();
                    },
                    icon: const Icon(Icons.login_rounded, size: 18),
                    label: Text(context.tr('Return to Live Sign In')),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  void _showDemoPreviewSheet({
    required String title,
    required String summary,
    List<String> details = const [],
  }) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: CustomerHomeAppearance.of(context).surface,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: CustomerHomeAppearance.of(context).electricBlue
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    context.tr(
                      _isLiveMode ? 'Service Summary' : 'Demo Preview',
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: CustomerHomeAppearance.of(context).accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(context.tr(title), style: theme.textTheme.headlineSmall),
                const SizedBox(height: 8),
                Text(context.tr(summary), style: theme.textTheme.bodyMedium),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ...details.map(
                    (line) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: Icon(
                              Icons.circle,
                              size: 6,
                              color: CustomerHomeAppearance.of(context).accent,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              context.tr(line),
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  child: Text(
                    context.tr(_isLiveMode ? 'Close' : 'Close Preview'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  CustomerHomeDemoState _resolveViewState() {
    if (!_isLiveMode) {
      return MockCustomerHomeData.stateFor(_scenario);
    }
    if (_liveLoading && _liveState == null) {
      return const CustomerHomeDemoState(
        scenario: CustomerHomeScenario.loading,
        isLoading: true,
      );
    }
    if (_liveError != null && _liveState == null) {
      return CustomerHomeDemoState(
        scenario: CustomerHomeScenario.error,
        isLoading: false,
        errorMessage: _liveError,
      );
    }
    return _liveState ??
        const CustomerHomeDemoState(
          scenario: CustomerHomeScenario.noVehicle,
          isLoading: false,
        );
  }

  @override
  Widget build(BuildContext context) {
    final baseTheme = Theme.of(context);
    final showDark =
        AppearanceScope.maybeOf(context) == null &&
        _darkHome &&
        _selectedTabIndex == 0;
    final resolvedTheme = showDark
        ? CustomerHomeAppearance.nightTheme(baseTheme)
        : baseTheme;
    // Reuse one palette across the customer workspace.
    final homeTheme = CustomerHomeAppearance.goldHomeTheme(resolvedTheme);
    return Theme(
      data: homeTheme,
      child: Builder(builder: (context) => _buildHomeScaffold(context)),
    );
  }

  Widget _buildHomeScaffold(BuildContext context) {
    final viewState = _resolveViewState();

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: LayoutBuilder(
          builder: (context, bounds) => Row(
            children: [
              if (bounds.maxWidth >= 34)
                Image.asset(
                  'assets/images/autocare_logo.png',
                  width: 32,
                  height: 32,
                  excludeFromSemantics: true,
                  color: CustomerHomeAppearance.of(context).accent,
                ),
              if (bounds.maxWidth >= 104) const SizedBox(width: 7),
              if (bounds.maxWidth >= 104 || bounds.maxWidth < 34)
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      context.tr('AutoCare'),
                      style: TextStyle(
                        color: CustomerHomeAppearance.of(context).accent,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          if (AppearanceScope.maybeOf(context) != null)
            const AppearanceButton()
          else if (_selectedTabIndex == 0)
            IconButton(
              key: const Key('customer_home_appearance_button'),
              tooltip: _darkHome ? 'Use light Home' : 'Use dark Home',
              isSelected: _darkHome,
              icon: const Icon(Icons.dark_mode_outlined),
              selectedIcon: const Icon(Icons.light_mode_outlined),
              onPressed: () => setState(() => _darkHome = !_darkHome),
            ),
          if (_isLiveMode) ...[
            IconButton(
              key: const Key('customer_notifications_button'),
              tooltip: context.tr('Notifications'),
              onPressed: _openNotificationsSheet,
              icon: const Icon(Icons.notifications_outlined),
            ),
            IconButton(
              key: const Key('live_refresh_button'),
              tooltip: context.tr('Refresh'),
              onPressed: _selectedTabIndex == 0
                  ? (_liveLoading ? null : _loadLiveHome)
                  : () => setState(() => _refreshes[_selectedTabIndex]++),
              icon: const Icon(Icons.refresh_rounded),
            ),
            if (widget.onSignOut != null)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child:
                    AppearanceScope.maybeOf(context) != null ||
                        MediaQuery.sizeOf(context).width < 380 ||
                        MediaQuery.textScalerOf(context).scale(14) > 18
                    ? IconButton(
                        key: const Key('customer_sign_out_button'),
                        onPressed: widget.onSignOut,
                        tooltip: context.tr('Sign Out'),
                        icon: const Icon(Icons.logout_rounded),
                      )
                    : TextButton(
                        key: const Key('customer_sign_out_button'),
                        onPressed: widget.onSignOut,
                        child: Text(context.tr('Sign Out')),
                      ),
              ),
          ] else
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: TextButton.icon(
                key: const Key('demo_controls_button'),
                onPressed: _openDemoScenarioSheet,
                icon: const Icon(Icons.tune_rounded, size: 18),
                label: Text(context.tr('Demo')),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: IndexedStack(
          key: ValueKey(_sessionEpoch),
          index: _selectedTabIndex,
          sizing: StackFit.expand,
          children: [
            for (var index = 0; index < 4; index++)
              if (!_visited.contains(index))
                const SizedBox.shrink()
              else
                TickerMode(
                  enabled: index == _selectedTabIndex,
                  child: ExcludeFocus(
                    excluding: index != _selectedTabIndex,
                    child: SingleChildScrollView(
                      key: index == 0
                          ? const Key('customer_home_scroll_view')
                          : ValueKey('customer_tab_$index'),
                      primary: false,
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      child: _buildTab(context, index, viewState),
                    ),
                  ),
                ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        key: const Key('customer_home_bottom_nav'),
        height: MediaQuery.textScalerOf(context).scale(12) >= 18 ? 69 : 59,
        animationDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        selectedIndex: _isLiveMode ? _selectedTabIndex : 0,
        onDestinationSelected: (idx) {
          if (!_isLiveMode) return;
          _selectTab(idx);
        },
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: context.tr('Home'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.build_outlined),
            selectedIcon: const Icon(Icons.build_rounded),
            label: context.tr('Services'),
            enabled: _isLiveMode,
          ),
          NavigationDestination(
            icon: const Icon(Icons.directions_car_outlined),
            selectedIcon: const Icon(Icons.directions_car_rounded),
            label: context.tr('Vehicles'),
            enabled: _isLiveMode,
          ),
          NavigationDestination(
            icon: const Icon(Icons.history_rounded),
            label: context.tr('History'),
            enabled: _isLiveMode,
          ),
        ],
      ),
    );
  }

  void _selectTab(int index, {int? vehicleId}) {
    if (!_isLiveMode ||
        !_stillValidSession() ||
        widget.repository == null ||
        widget.session == null) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      if (vehicleId != null) {
        _historyVehicleId = vehicleId;
        _historyRequest++;
      }
      _visited.add(index);
      _selectedTabIndex = index;
    });
  }

  Future<void> _deleteRequest() async {
    final epoch = _sessionEpoch;
    final session = widget.session;
    final repo = widget.repository;
    if (session == null || repo == null || !_stillValidSession()) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(context.tr('Request account deletion?')),
        content: Text(
          context.tr(
            'The workshop will verify your identity and review your account and associated data for deletion. Some service and invoice records may need to be retained. This request does not immediately delete data.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Send request')),
          ),
        ],
      ),
    );
    if (confirmed != true ||
        !mounted ||
        epoch != _sessionEpoch ||
        !_stillValidSession()) {
      return;
    }
    String message;
    try {
      await repo.requestDeletion(session.token);
      message = 'Deletion request received for workshop review.';
    } catch (_) {
      message = 'Could not confirm the request. Retry or contact the workshop.';
    }
    if (mounted && epoch == _sessionEpoch && _stillValidSession()) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.tr(message))));
    }
  }

  Widget _buildTab(
    BuildContext context,
    int index,
    CustomerHomeDemoState viewState,
  ) {
    final epoch = _sessionEpoch;
    if (index == 0) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!_isLiveMode) ...[
            const _TopDemoDataStrip(),
            const SizedBox(height: 10),
          ] else
            const SizedBox(height: 6),
          if (_isLiveMode && _liveState != null && _liveError != null)
            Text(
              context.tr(
                'Refresh failed. Showing last known data. $_liveError',
              ),
            ),
          _buildBodyContent(context, viewState),
          if (_isLiveMode)
            TextButton(
              onPressed: _deleteRequest,
              child: Text(context.tr('Request account deletion')),
            ),
        ],
      );
    }
    final session = widget.session!;
    final repo = widget.repository!;
    bool current(int gen, int userId) =>
        mounted && epoch == _sessionEpoch && _stillValidSession();
    return switch (index) {
      1 => CustomerServicesTab(
        session: session,
        sessionGeneration: widget.sessionGeneration,
        repository: repo,
        isSessionActive: current,
        refreshRevision: _refreshes[index],
        onBooked: () {
          if (epoch == _sessionEpoch && _stillValidSession()) _loadLiveHome();
        },
      ),
      2 => CustomerVehiclesTab(
        session: session,
        sessionGeneration: widget.sessionGeneration,
        repository: repo,
        isSessionActive: current,
        refreshRevision: _refreshes[index],
        onSelectVehicleForHistory: (id) => _selectTab(3, vehicleId: id),
      ),
      _ => CustomerHistoryTab(
        key: ValueKey(_historyRequest),
        session: session,
        sessionGeneration: widget.sessionGeneration,
        repository: repo,
        isSessionActive: current,
        refreshRevision: _refreshes[index],
        initialVehicleId: _historyVehicleId,
      ),
    };
  }

  Widget _buildBodyContent(BuildContext context, CustomerHomeDemoState state) {
    if (state.isLoading) {
      return _LoadingCard();
    }

    if (state.errorMessage != null) {
      return _ErrorCard(
        message: state.errorMessage!,
        onRetry: _isLiveMode
            ? _loadLiveHome
            : () => _selectScenario(CustomerHomeScenario.activeWithEta),
      );
    }

    // 1. Active, Waiting for Parts, or Cancelled service order:
    //    Studio gauge, vehicle facts, service action, then the full step timeline.
    if (state.activeOrder != null) {
      final order = state.activeOrder!;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ServiceBayHero(order: order, vehicle: state.vehicle),
          const SizedBox(height: 8),
          WorkshopFactStrip(
            key: const Key('vehicle_fact_strip'),
            facts: [
              if (state.vehicle case final vehicle?) ...[
                WorkshopFact(
                  Icons.speed_rounded,
                  'Odometer',
                  formatWorkshopDistance(vehicle.currentOdometerKm),
                ),
                WorkshopFact(Icons.pin_outlined, 'Plate', vehicle.plateNumber),
              ],
              WorkshopFact(
                Icons.receipt_long_outlined,
                'Work order',
                order.orderNumber,
              ),
            ],
          ),
          const SizedBox(height: 9),
          _DashboardServiceCard(
            order: order,
            action: _PrimaryNavyCtaButton(
              buttonKey: const Key('view_service_details_button'),
              label: 'View Service Details',
              onPressed: () {
                if (_isLiveMode &&
                    order.serviceOrderId != null &&
                    widget.session != null &&
                    widget.repository != null) {
                  Navigator.of(context)
                      .push<void>(
                        MaterialPageRoute(
                          builder: (_) => ServiceDetailsScreen(
                            serviceOrderId: order.serviceOrderId!,
                            session: widget.session!,
                            sessionGeneration: widget.sessionGeneration,
                            repository: widget.repository!,
                            isSessionActive: widget.isSessionActive,
                          ),
                        ),
                      )
                      .then((_) {
                        if (_stillValidSession()) {
                          _loadLiveHome();
                        }
                      });
                  return;
                }
                _showDemoPreviewSheet(
                  title: 'Service Order ${order.orderNumber}',
                  summary: 'This is a sample service order. Sign in to view your own service details.',
                  details: [
                    'Status: ${order.status.label}',
                    if (order.reportedProblem.isNotEmpty)
                      'Reported issue: ${order.reportedProblem}',
                    if (order.status == JobStatus.cancelled)
                      'Cancellation reason: ${order.cancellationReason ?? 'Recorded by service advisor'}'
                    else
                      'Estimated pickup: ${order.estimatedCompletionLabel ?? 'No pickup estimate yet'}',
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 9),
          ServiceStepRow(
            status: order.status,
            // Display the Waiting for Parts reason once (in the hero update)
            // rather than repeating it in the pause banner below.
            detailNote: order.status == JobStatus.waitingForParts
                ? null
                : order.cancellationReason,
          ),
        ],
      );
    }

    // 2. No active service, but an upcoming confirmed appointment exists.
    if (state.upcomingAppointment != null) {
      final appointment = state.upcomingAppointment!;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _UpcomingAppointmentHeroCard(
            appointment: appointment,
            onViewAppointment: () => _showDemoPreviewSheet(
              title: 'Appointment ${appointment.appointmentNumber}',
              summary: 'Appointment details will be built in a later pass. Current booking:',
              details: [
                'Scheduled: ${appointment.requestedDateTimeLabel}',
                if (appointment.requestedServices.isNotEmpty)
                  'Services: ${appointment.requestedServices.join(', ')}',
                if (appointment.problemDescription.isNotEmpty)
                  'Notes: ${appointment.problemDescription}',
              ],
            ),
          ),
          if (state.vehicle != null) ...[
            const SizedBox(height: 12),
            VehicleVisualCard(vehicle: state.vehicle!),
          ],
        ],
      );
    }

    // 3. Vehicle registered, no active service and no appointment -> Book Service.
    if (state.vehicle != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _EmptyActionCard(
            key: const Key('book_service_card'),
            icon: Icons.event_available_outlined,
            title: 'No active service right now',
            subtitle: 'Your vehicle is ready. Schedule your next maintenance visit when needed.',
            buttonLabel: 'Book Service',
            onAction: () => _showDemoPreviewSheet(
              title: 'Book Service',
              summary:
                  'The appointment booking flow is planned for the next pass.',
              details: [
                'Vehicle: ${state.vehicle!.displayName} (${state.vehicle!.plateNumber})',
                'You will be able to pick a date, service types, and describe any issue.',
              ],
            ),
          ),
          const SizedBox(height: 12),
          VehicleVisualCard(vehicle: state.vehicle!),
        ],
      );
    }

    // 4. No vehicle registered -> honest Add Vehicle CTA (not Book Service).
    return _EmptyActionCard(
      key: const Key('add_vehicle_card'),
      icon: Icons.directions_car_outlined,
      title: 'Add your first vehicle',
      subtitle: 'Register your vehicle to track workshop progress, view service history, and book appointments.',
      buttonLabel: 'Add Vehicle',
      onAction: () => _showDemoPreviewSheet(
        title: 'Add Vehicle',
        summary: 'Vehicle registration will be implemented in the next pass.',
        details: [
          'Required fields: License plate, make, model, and year.',
          'Optional: VIN and current odometer reading.',
        ],
      ),
    );
  }
}

class _TopDemoDataStrip extends StatelessWidget {
  const _TopDemoDataStrip();

  @override
  Widget build(BuildContext context) {
    final appearance = CustomerHomeAppearance.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        key: const Key('demo_data_badge'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: appearance.accentWash,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 14,
              color: appearance.accent,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                context.tr('Demo data'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: appearance.accent,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The dial follows order stages. The vehicle and paused states stay still.
class _ServiceBayHero extends StatelessWidget {
  const _ServiceBayHero({required this.order, this.vehicle});

  final DemoActiveServiceOrder order;
  final DemoVehicleSummary? vehicle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appearance = CustomerHomeAppearance.of(context);

    final progress = ServiceRingState.fromStatus(order.status);
    final ringColor = switch (order.status) {
      JobStatus.waitingForParts => appearance.warning,
      JobStatus.completed => appearance.emeraldFg,
      JobStatus.delivered => appearance.deliveredFg,
      JobStatus.cancelled => appearance.muted,
      _ => appearance.ring,
    };
    final stageLabel = progress.isCancelled
        ? 'Cancelled'
        : '${progress.activeSegmentIndex + 1} of 4';

    return Container(
      key: const Key('active_service_hero_card'),
      clipBehavior: Clip.antiAlias,
      decoration: appearance.panel.copyWith(
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 15, 16, 2),
            child: Text(
              context.tr(vehicle?.displayName ?? 'Vehicle overview'),
              style: theme.textTheme.titleMedium?.copyWith(
                color: appearance.text,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          SizedBox(
            height: 214,
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                Positioned.fill(
                  child: ExcludeSemantics(
                    child: Builder(
                      builder: (context) {
                        Widget dial(double amount) => CustomPaint(
                          key: const Key('dashboard_service_dial'),
                          painter: _DashboardDial(progress, ringColor, amount),
                        );
                        if (progress.isPaused ||
                            progress.isCancelled ||
                            MediaQuery.disableAnimationsOf(context) ||
                            !TickerMode.valuesOf(context).enabled) {
                          return dial(1);
                        }
                        return TweenAnimationBuilder<double>(
                          key: ValueKey(order.status),
                          tween: Tween(begin: 0, end: 1),
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutCubic,
                          builder: (_, value, _) => dial(value),
                        );
                      },
                    ),
                  ),
                ),
                Positioned(
                  top: 41,
                  left: 10,
                  right: 10,
                  child: ExcludeSemantics(
                    child: Text(
                      context.tr(stageLabel),
                      textAlign: TextAlign.center,
                      textScaler: MediaQuery.textScalerOf(context)
                          .clamp(maxScaleFactor: 1.2),
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: appearance.accent,
                        fontSize: 24,
                        height: 1,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 72,
                  left: 10,
                  right: 10,
                  child: ExcludeSemantics(
                    child: Text(
                      context.tr('Service stages'),
                      textAlign: TextAlign.center,
                      textScaler: MediaQuery.textScalerOf(context)
                          .clamp(maxScaleFactor: 1.2),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: appearance.muted,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 0,
                  left: 3,
                  right: 3,
                  child: StudioVehicleStage(
                    status: order.status,
                    imageAssetPath: vehicle?.imageAssetPath,
                    vehicleLabel:
                        vehicle?.displayName ?? 'Vehicle illustration',
                    showGearBackdrop: false,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardServiceCard extends StatelessWidget {
  const _DashboardServiceCard({required this.order, required this.action});
  final DemoActiveServiceOrder order;
  final Widget action;

  (String eyebrow, String headline) _resolveHeroCopy() {
    switch (order.status) {
      case JobStatus.inService:
        return (
          'Estimated pickup',
          order.estimatedCompletionLabel ?? 'No pickup estimate yet',
        );
      case JobStatus.waitingForParts:
        return ('Service paused', 'Waiting for parts');
      case JobStatus.completed:
        return ('Service complete', 'Ready for pickup');
      case JobStatus.delivered:
        return ('Handover complete', 'Vehicle delivered');
      case JobStatus.cancelled:
        return ('Service status', 'Service cancelled');
      case JobStatus.pending:
        if (order.estimatedCompletionLabel != null) {
          return ('Estimated pickup', order.estimatedCompletionLabel!);
        }
        return ('Check-in complete', 'Queued for service');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appearance = CustomerHomeAppearance.of(context);
    final (heroEyebrow, heroHeadline) = _resolveHeroCopy();
    final progress = ServiceRingState.fromStatus(order.status);
    return WorkshopPanel(
      key: const Key('dashboard_service_update'),
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 5,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChangeFeedback(
                value: order.status,
                paused: progress.isPaused,
                child: StatusBadge(
                  status: order.status,
                  key: const Key('hero_status_pill'),
                ),
              ),
              Text(
                context.tr(heroEyebrow),
                key: const Key('service_hero_eyebrow'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: appearance.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            context.tr(heroHeadline),
            key: const Key('service_eta_value'),
            style: theme.textTheme.titleLarge?.copyWith(
              color: appearance.text,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 5),
          Text(
            context.tr(order.technicianUpdate),
            key: const Key('technician_update_text'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: appearance.muted,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),
          action,
        ],
      ),
    );
  }
}

class _DashboardDial extends CustomPainter {
  const _DashboardDial(this.progress, this.color, this.sweep);
  final double sweep;
  final ServiceRingState progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, 77);
    final radius = math.min(size.width * .24, 64.0);
    final rect = Rect.fromCircle(center: center, radius: radius);
    final grid = Paint()..color = color.withValues(alpha: .065);
    for (var x = (size.width / 2) % 18; x < size.width; x += 18) {
      canvas.drawLine(Offset(x, 6), Offset(x, 196), grid);
    }
    for (var y = 14.0; y < 195; y += 18) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    canvas.drawCircle(
      center,
      radius + 24,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: .16), Colors.transparent],
        ).createShader(Rect.fromCircle(center: center, radius: radius + 24)),
    );
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    final tick = Paint()
      ..color = color.withValues(alpha: .27)
      ..strokeWidth = 1;
    for (var i = 0; i < 32; i++) {
      final angle = -math.pi / 2 + i * math.pi / 16;
      final ray = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        center + ray * (radius + 7),
        center + ray * (radius + (i % 8 == 0 ? 13 : 10)),
        tick,
      );
    }
    for (var i = 0; i < 4; i++) {
      final start = -math.pi / 2 + i * math.pi / 2 + .08;
      final extent = math.pi / 2 - .16;
      arc.color = color.withValues(
        alpha: i < progress.completedSegments ? .92 : .20,
      );
      canvas.drawArc(
        rect,
        start,
        i < progress.completedSegments ? extent * sweep : extent,
        false,
        arc,
      );
      if (progress.isPaused && i == progress.activeSegmentIndex) {
        arc.color = color.withValues(alpha: .94);
        for (var dash = 0; dash < 5; dash++) {
          canvas.drawArc(
            rect,
            start + dash * extent / 5,
            extent / 10,
            false,
            arc,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_DashboardDial old) =>
      old.sweep != sweep ||
      old.progress.status != progress.status ||
      old.color != color;
}

class _UpcomingAppointmentHeroCard extends StatelessWidget {
  const _UpcomingAppointmentHeroCard({
    required this.appointment,
    required this.onViewAppointment,
  });

  final DemoUpcomingAppointment appointment;
  final VoidCallback onViewAppointment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appearance = CustomerHomeAppearance.of(context);

    return Container(
      key: const Key('upcoming_appointment_card'),
      decoration: BoxDecoration(
        color: appearance.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: appearance.border),
        boxShadow: appearance.cardShadows,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: CustomerHomeAppearance.of(context).electricBlue
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    context.tr('Confirmed Appointment'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: appearance.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  context.id(appointment.appointmentNumber),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              context.tr(appointment.requestedDateTimeLabel),
              style: theme.textTheme.titleMedium?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              context.tr(appointment.requestedServices.join(' • ')),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            _PrimaryNavyCtaButton(
              buttonKey: const Key('view_appointment_button'),
              label: 'View Appointment',
              onPressed: onViewAppointment,
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyActionCard extends StatelessWidget {
  const _EmptyActionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String buttonLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appearance = CustomerHomeAppearance.of(context);

    return Container(
      decoration: BoxDecoration(
        color: appearance.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: appearance.border),
        boxShadow: appearance.cardShadows,
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 28, color: appearance.accent),
            const SizedBox(height: 12),
            Text(context.tr(title), style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(context.tr(subtitle), style: theme.textTheme.bodySmall),
            const SizedBox(height: 16),
            _PrimaryNavyCtaButton(label: buttonLabel, onPressed: onAction),
          ],
        ),
      ),
    );
  }
}

/// Primary CTA button with a subtle vertical navy gradient (#133B63 -> #0A2540)
/// for gentle tactile depth without glossy highlights.
class _PrimaryNavyCtaButton extends StatelessWidget {
  const _PrimaryNavyCtaButton({
    this.buttonKey,
    required this.label,
    required this.onPressed,
  });

  final Key? buttonKey;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final appearance = CustomerHomeAppearance.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: appearance.ctaGradient,
        borderRadius: BorderRadius.circular(14),
        boxShadow: appearance.ctaShadows,
      ),
      child: FilledButton(
        key: buttonKey,
        style: FilledButton.styleFrom(
          backgroundColor: Colors.transparent,
          foregroundColor: appearance.ctaForeground,
          shadowColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
        ),
        onPressed: onPressed,
        child: Text(context.tr(label)),
      ),
    );
  }
}

class _LoadingCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final appearance = CustomerHomeAppearance.of(context);
    return Card(
      key: const Key('customer_home_loading_card'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.directions_car_outlined, color: appearance.accent),
            const SizedBox(height: 16),
            Text(
              context.tr('Loading your vehicle status...'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appearance = CustomerHomeAppearance.of(context);

    return Card(
      key: const Key('customer_home_error_card'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 28,
              color: appearance.error,
            ),
            const SizedBox(height: 12),
            Text(
              context.tr('Could not load status'),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(context.errorText(message), style: theme.textTheme.bodySmall),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('retry_status_button'),
              onPressed: onRetry,
              child: Text(context.tr('Try Again')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Owner-only in-app notifications feed (FR-12 / FR-18). Shows only the
/// customer-safe notification message; never workshop-internal notes.
class _CustomerNotificationsSheet extends StatefulWidget {
  const _CustomerNotificationsSheet({
    required this.session,
    required this.repository,
  });

  final AuthSession session;
  final ServiceOrderRepository repository;

  @override
  State<_CustomerNotificationsSheet> createState() =>
      _CustomerNotificationsSheetState();
}

class _CustomerNotificationsSheetState
    extends State<_CustomerNotificationsSheet> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await widget.repository.fetchCustomerNotifications(
        token: widget.session.token,
      );
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load notifications.';
        _loading = false;
      });
    }
  }

  Future<void> _markRead(int id) async {
    try {
      await widget.repository.markNotificationRead(
        token: widget.session.token,
        notificationId: id,
      );
      if (!mounted) return;
      setState(() {
        _items = _items
            .map(
              (n) => (n['notificationId'] as num).toInt() == id
                  ? {...n, 'isRead': true}
                  : n,
            )
            .toList();
      });
    } catch (_) {
      // Keep the item unread on failure; no stale error surfaced.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.6,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            key: const Key('customer_notifications_sheet'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.tr('Notifications'),
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _loading
                    ? Center(child: Text(context.tr('Loading notifications…')))
                    : _error != null
                    ? Text(
                        context.errorText(_error!),
                        style: theme.textTheme.bodySmall,
                      )
                    : _items.isEmpty
                    ? Text(
                        context.tr('No notifications yet.'),
                        style: theme.textTheme.bodySmall,
                      )
                    : ListView.separated(
                        itemCount: _items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final n = _items[i];
                          final id = (n['notificationId'] as num).toInt();
                          final isRead = n['isRead'] == true;
                          return Container(
                            key: Key('notification_item_$id'),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isRead
                                  ? CustomerHomeAppearance.of(context).surface
                                  : CustomerHomeAppearance.of(context)
                                        .inServiceBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isRead
                                    ? CustomerHomeAppearance.of(context).border
                                    : CustomerHomeAppearance.of(context)
                                          .inServiceBorder,
                              ),
                            ),
                            child: Flex(
                              direction:
                                  MediaQuery.textScalerOf(context).scale(14) >
                                      19
                                  ? Axis.vertical
                                  : Axis.horizontal,
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Flexible(
                                  fit: FlexFit.loose,
                                  child: Text(
                                    context.tr(n['message'] as String),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: CustomerHomeAppearance.of(context)
                                          .text,
                                      fontWeight: isRead
                                          ? FontWeight.w400
                                          : FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (!isRead)
                                  TextButton(
                                    key: Key('notification_read_$id'),
                                    onPressed: () => _markRead(id),
                                    child: Text(context.tr('Mark read')),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

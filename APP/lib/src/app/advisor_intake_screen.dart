import '../styles/strings.dart';

import 'dart:math';

import 'package:flutter/material.dart';

import '../components/refresh_surface.dart';
import '../components/session_feedback.dart';

import '../components/status_badge.dart';
import '../storage/api_config.dart';
import '../storage/auth_repository.dart';
import '../storage/service_order_repository.dart';
import '../styles/appearance_scope.dart';
import '../styles/customer_home_appearance.dart';
import '../utils/app_enums.dart';
import 'advisor_actions.dart';
import 'advisor_estimate_screen.dart';
import 'advisor_invoice_handover_screen.dart';
import 'advisor_parts_screen.dart';
import 'intake_dialog.dart';
import 'owner_activation_screen.dart';
import 'customer_tabs_views.dart';

/// Minimal Phase 2A Service Advisor screen:
/// - Walk-in vehicle check-in creating a real PENDING service order (FR-04, FR-05)
/// - Never auto-approves the estimate (estimate_approved remains NULL)
/// - Sets or clears pickup estimates in the service center's configured time zone (FR-16)
/// - Protects against double submissions via in-flight lock + Idempotency-Key
class AdvisorIntakeScreen extends StatefulWidget {
  const AdvisorIntakeScreen({
    super.key,
    required this.session,
    this.sessionGeneration = 0,
    this.isSessionActive,
    required this.repository,
    required this.onSignOut,
    this.nowUtcProvider,
  });

  final AuthSession session;
  final int sessionGeneration;
  final bool Function(int generation, int userId)? isSessionActive;
  final ServiceOrderRepository repository;
  final VoidCallback onSignOut;
  final DateTime Function()? nowUtcProvider;

  @override
  State<AdvisorIntakeScreen> createState() => _AdvisorIntakeScreenState();
}

class _AdvisorIntakeScreenState extends State<AdvisorIntakeScreen> {
  final _odometerController = TextEditingController();
  final _problemController = TextEditingController();
  final _findingsController = TextEditingController();
  final _random = Random();

  SessionFeedback _feedback = SessionFeedback();
  bool _loading = true;
  bool _hasData = false;
  bool get _writing => _working || _submitting || _fetching;
  bool get _locked => _loading || _writing || _loadError != null;
  bool _submitting = false;
  String? _loadError;
  String? _formError;
  String? _lastCreatedMessage;

  List<AdvisorCustomerOption> _customers = const [];
  List<AdvisorOrderSummary> _orders = const [];
  AdvisorCustomerOption? _selectedCustomer;
  AdvisorVehicleOption? _selectedVehicle;
  String? _selectedEtaUtcIso;
  String? _selectedEtaDisplay;
  late String _draftIdempotencyKey;

  DateTime get _nowUtc =>
      widget.nowUtcProvider?.call() ?? DateTime.now().toUtc();

  @override
  void initState() {
    super.initState();
    _draftIdempotencyKey = _generateIdempotencyKey();
    _loadData();
  }

  @override
  void dispose() {
    _odometerController.dispose();
    _problemController.dispose();
    _findingsController.dispose();
    super.dispose();
  }

  String _generateIdempotencyKey() {
    final ts = DateTime.now().toUtc().microsecondsSinceEpoch;
    final rand = _random.nextInt(1 << 30).toRadixString(36);
    return 'intake-$ts-$rand';
  }

  bool _expanded = false;
  bool _working = false;
  bool _fetching = false;
  String? _appointmentError;
  List<Booking> _appointments = const [];
  int _revision = 0;

  bool Function() _sessionGuard() {
    final generation = widget.sessionGeneration;
    final user = widget.session.userId;
    final token = widget.session.token;
    return () =>
        mounted &&
        generation == widget.sessionGeneration &&
        user == widget.session.userId &&
        token == widget.session.token &&
        _stillValidSession();
  }

  @override
  void didUpdateWidget(covariant AdvisorIntakeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.sessionGeneration != oldWidget.sessionGeneration ||
        widget.session.userId != oldWidget.session.userId ||
        widget.session.token != oldWidget.session.token) {
      _feedback = SessionFeedback();
      _hasData = _expanded = _working = _fetching = _submitting = false;
      _appointments = const [];
      _orders = const [];
      _customers = const [];
      _selectedCustomer = null;
      _selectedVehicle = null;
      _odometerController.clear();
      _problemController.clear();
      _findingsController.clear();
      _selectedEtaUtcIso = _selectedEtaDisplay = _formError =
          _lastCreatedMessage = _appointmentError = null;
      _draftIdempotencyKey = _generateIdempotencyKey();
      _loadData();
    }
  }

  Future<void> _fetchBookings() async {
    final current = _sessionGuard();
    if (!current() || _fetching) return;
    setState(() {
      _fetching = true;
      _appointmentError = null;
    });
    try {
      final rows = await widget.repository.fetchAppointments(
        token: widget.session.token,
      );
      if (current()) setState(() => _appointments = rows);
    } catch (e) {
      if (current()) {
        setState(() {
          _appointmentError = e is ApiException
              ? e.message
              : 'Unable to load appointments.';
        });
      }
    } finally {
      if (current()) setState(() => _fetching = false);
    }
  }

  Future<void> _act({Booking? booking, AdvisorOrderSummary? order}) async {
    final current = _sessionGuard();
    if (!current() || _locked) return;
    setState(() => _working = true);
    try {
      final result = await showDialog<AdvisorConfirmation>(
        context: context,
        builder: (_) => order == null
            ? AdvisorActionDialog.checkIn(booking!)
            : AdvisorActionDialog.cancel(order),
      );
      if (!current() || result == null) return;
      String message;
      bool failed = false;
      bool conflict = false;
      try {
        final token = widget.session.token;
        if (order == null) {
          final created = await widget.repository.convertAppointmentToOrder(
            token: token,
            appointmentId: booking!['appointmentId'],
            odometerInKm: int.parse(result.input),
          );
          message = 'Created ${created["orderNumber"]} (Pending)';
        } else {
          final cancelled = await widget.repository.cancelServiceOrder(
            token: token,
            serviceOrderId: order.serviceOrderId,
            reason: result.input,
            customerApprovedCancellation:
                order.status == JobStatus.inService && result.confirmed,
            customerRefusedDelay:
                order.status == JobStatus.waitingForParts && result.confirmed,
          );
          if (!mounted || !current()) return;
          message = 'Cancelled ${context.id(order.orderNumber)}.';
          if ((cancelled['preservedUsedParts'] ?? 0) > 0) {
            message += ' Used parts were retained.';
          }
        }
      } on ApiException catch (e) {
        failed = true;
        conflict = e.statusCode == 409;
        message = e.message;
      } catch (_) {
        failed = true;
        message = 'Could not confirm the change. Check the refreshed list before retrying.';
      }
      if (!current()) return;
      await _loadData();
      if (!current()) return;
      if (booking != null) {
        final id = _appointments
            .where((a) => a['appointmentId'] == booking['appointmentId'])
            .firstOrNull?['convertedServiceOrderId'];
        if (id != null && conflict) {
          final match = _orders
              .where((o) => o.serviceOrderId == id)
              .firstOrNull;
          message += ' Existing order: ${match?.orderNumber ?? "#$id"}.';
        }
      }
      setState(() => _lastCreatedMessage = message);
      if (mounted && (order != null || _loadError != null)) {
        final bar = SnackBar(
          content: Text(
            failed ? context.errorText(message) : context.tr(message),
          ),
        );
        if (failed) {
          _feedback.error(bar);
        } else {
          _feedback.success(bar);
        }
      }
    } finally {
      if (current()) setState(() => _working = false);
    }
  }

  Future<void> _loadData() async {
    final current = _sessionGuard();
    if (!current()) return;
    final revision = ++_revision;
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      if (_expanded) await _fetchBookings();
      if (!current() || revision != _revision) return;
      final results = await Future.wait([
        widget.repository.fetchAdvisorIntakeOptions(
          token: widget.session.token,
        ),
        widget.repository.fetchAdvisorOrders(
          token: widget.session.token,
          nowUtc: _nowUtc,
        ),
      ]);
      if (!current() || revision != _revision) return;
      final customers = results[0] as List<AdvisorCustomerOption>;
      final orders = results[1] as List<AdvisorOrderSummary>;

      final previous = _selectedCustomer;
      var nextCustomer = customers
          .where((c) => c.customerId == previous?.customerId)
          .firstOrNull;
      // Intake options omit owners who have no vehicles yet.
      if (nextCustomer == null &&
          previous != null &&
          previous.vehicles.isEmpty) {
        nextCustomer = previous;
      }
      if (previous == null && customers.length == 1) {
        nextCustomer = customers.single;
      }
      final vehicles = nextCustomer?.vehicles ?? const <AdvisorVehicleOption>[];
      final nextVehicle =
          vehicles
              .where((v) => v.vehicleId == _selectedVehicle?.vehicleId)
              .firstOrNull ??
          (vehicles.length == 1 ? vehicles.single : null);

      setState(() {
        _customers = [
          ...customers,
          if (nextCustomer != null && !customers.contains(nextCustomer))
            nextCustomer,
        ];
        _orders = orders;
        _selectedCustomer = nextCustomer;
        if (nextVehicle?.vehicleId != _selectedVehicle?.vehicleId ||
            _odometerController.text.isEmpty) {
          _odometerController.text =
              nextVehicle?.currentOdometerKm.toString() ?? '';
        }
        _selectedVehicle = nextVehicle;
        _hasData = true;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!current() || revision != _revision) return;
      setState(() {
        _loadError = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!current() || revision != _revision) return;
      setState(() {
        _loadError = 'Unable to load advisor intake data.';
        _loading = false;
      });
    }
  }

  Future<void> _vehicleAction(bool history) async {
    final current = _sessionGuard();
    final v = _selectedVehicle;
    if (v == null || _locked || !current()) return;
    final vehicle = <String, dynamic>{
      'vehicleId': v.vehicleId,
      'make': v.make,
      'model': v.model,
      'modelYear': v.modelYear,
      'plateNumber': v.plateNumber,
    };
    final session = widget.session;
    final generation = widget.sessionGeneration;
    final repo = widget.repository;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: Text(
              context.tr(history ? 'Vehicle history' : 'Book appointment'),
            ),
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: history
                  ? CustomerHistoryTab(
                      session: session,
                      sessionGeneration: generation,
                      repository: repo,
                      advisorVehicle: vehicle,
                      isSessionActive: (_, _) => current(),
                    )
                  : CustomerServicesTab(
                      session: session,
                      sessionGeneration: generation,
                      repository: repo,
                      advisorVehicle: vehicle,
                      isSessionActive: (_, _) => current(),
                      onBooked: () {
                        if (current()) _fetchBookings();
                      },
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openOwnerActivation({bool recovery = false}) async {
    final owner = _selectedCustomer;
    final session = widget.session;
    final generation = widget.sessionGeneration;
    if (session.role != UserRole.serviceAdvisor ||
        owner == null ||
        (recovery ? !owner.hasLogin : !owner.canActivate) ||
        !_stillValidSession()) {
      return;
    }
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AdvisorActivationDialog(
        repository: widget.repository,
        recovery: recovery,
        sessionToken: session.token,
        customer: owner,
        isCurrent: () =>
            mounted &&
            widget.sessionGeneration == generation &&
            identical(widget.session, session) &&
            _stillValidSession(),
      ),
    );
  }

  Future<void> _openIntake(IntakeAction action) async {
    final owner = _selectedCustomer;
    final current = _sessionGuard();
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => IntakeDialog(
        action: action,
        repository: widget.repository,
        token: widget.session.token,
        owner: owner,
      ),
    );
    if (!current() || data == null) return;
    if (action == IntakeAction.deactivate || action == IntakeAction.edit) {
      if (action == IntakeAction.edit) {
        final updated = AdvisorCustomerOption.fromJson({
          ...data['customer'] as Map<String, dynamic>,
          'vehicles': [],
          'username': owner!.username,
        });
        final edited = AdvisorCustomerOption(
          customerId: updated.customerId,
          fullName: updated.fullName,
          phone: updated.phone,
          email: updated.email,
          address: updated.address,
          username: owner.username,
          hasLogin: owner.hasLogin,
          vehicles: owner.vehicles,
        );
        _customers = [
          for (final c in _customers)
            if (c.customerId == edited.customerId) edited else c,
        ];
        _onCustomerChanged(edited);
      }
      if (action == IntakeAction.deactivate) {
        _customers = _customers
            .where((c) => c.customerId != owner!.customerId)
            .toList();
        _onCustomerChanged(null);
      }
      await _loadData();
      return;
    }
    final added = action == IntakeAction.vehicle
        ? AdvisorVehicleOption.fromJson(data)
        : null;
    final customer = added == null
        ? AdvisorCustomerOption.fromJson(data)
        : AdvisorCustomerOption(
            customerId: owner!.customerId,
            fullName: owner.fullName,
            phone: owner.phone,
            email: owner.email,
            address: owner.address,
            username: owner.username,
            isActive: owner.isActive,
            hasLogin: owner.hasLogin,
            vehicles: [...owner.vehicles, added],
          );
    _customers = [
      ..._customers.where((c) => c.customerId != customer.customerId),
      customer,
    ];
    _onCustomerChanged(customer);
    if (added != null) _onVehicleChanged(added);
  }

  void _onCustomerChanged(AdvisorCustomerOption? customer) {
    final vehicle = customer != null && customer.vehicles.length == 1
        ? customer.vehicles.first
        : null;
    setState(() {
      _selectedCustomer = customer;
      _selectedVehicle = vehicle;
      _odometerController.text = vehicle != null
          ? vehicle.currentOdometerKm.toString()
          : '';
      _formError = null;
      _draftIdempotencyKey = _generateIdempotencyKey();
    });
  }

  void _onVehicleChanged(AdvisorVehicleOption? vehicle) {
    setState(() {
      _selectedVehicle = vehicle;
      _odometerController.text = vehicle != null
          ? vehicle.currentOdometerKm.toString()
          : '';
      _formError = null;
      _draftIdempotencyKey = _generateIdempotencyKey();
    });
  }

  List<({String label, String utcIso})> _etaPresets() {
    final centerNow = _nowUtc.add(widget.repository.serviceCenterOffset);
    final tomorrow = centerNow.add(const Duration(days: 1));
    final todayEveningIso = ServiceOrderRepository.toServiceCenterUtcIso(
      year: centerNow.year,
      month: centerNow.month,
      day: centerNow.day,
      hour: 18,
      minute: 0,
      serviceCenterOffset: widget.repository.serviceCenterOffset,
    );
    final tonightNearMidnightIso = ServiceOrderRepository.toServiceCenterUtcIso(
      year: centerNow.year,
      month: centerNow.month,
      day: centerNow.day,
      hour: 23,
      minute: 45,
      serviceCenterOffset: widget.repository.serviceCenterOffset,
    );
    final tomorrowMorningIso = ServiceOrderRepository.toServiceCenterUtcIso(
      year: tomorrow.year,
      month: tomorrow.month,
      day: tomorrow.day,
      hour: 10,
      minute: 30,
      serviceCenterOffset: widget.repository.serviceCenterOffset,
    );
    return [
      (label: 'Today, 6:00 PM', utcIso: todayEveningIso),
      (label: 'Today, 11:45 PM', utcIso: tonightNearMidnightIso),
      (label: 'Tomorrow, 10:30 AM', utcIso: tomorrowMorningIso),
    ];
  }

  Future<void> _submitIntake() async {
    final current = _sessionGuard();
    if (_locked || !current()) return;
    final customer = _selectedCustomer;
    final vehicle = _selectedVehicle;
    if (customer == null || vehicle == null) {
      setState(() => _formError = 'Select a customer and vehicle.');
      return;
    }

    final odometer = int.tryParse(_odometerController.text.trim());
    if (odometer == null || odometer < 0) {
      setState(
        () => _formError = 'Enter a valid non-negative odometer reading.',
      );
      return;
    }
    if (odometer < vehicle.currentOdometerKm) {
      setState(
        () => _formError =
            'Odometer cannot be less than ${vehicle.currentOdometerKm} km.',
      );
      return;
    }

    final problem = _problemController.text.trim();
    if (problem.isEmpty) {
      setState(() => _formError = 'Reported problem is required.');
      return;
    }

    setState(() {
      _submitting = true;
      _formError = null;
    });

    try {
      final created = await widget.repository.createServiceOrder(
        token: widget.session.token,
        customerId: customer.customerId,
        vehicleId: vehicle.vehicleId,
        odometerInKm: odometer,
        reportedProblem: problem,
        inspectionFindings: _findingsController.text.trim().isEmpty
            ? null
            : _findingsController.text.trim(),
        estimatedCompletionUtcIso: _selectedEtaUtcIso,
        idempotencyKey: _draftIdempotencyKey,
        nowUtc: _nowUtc,
      );
      if (!current()) return;
      setState(() {
        _lastCreatedMessage =
            'Created ${context.id(created.orderNumber)} (${created.status.label}) for ${created.customerName}';
        _problemController.clear();
        _findingsController.clear();
        _selectedEtaUtcIso = null;
        _selectedEtaDisplay = null;
        _draftIdempotencyKey = _generateIdempotencyKey();
      });
      await _loadData();
    } on ApiException catch (e) {
      if (!current()) return;
      setState(() => _formError = e.message);
    } catch (_) {
      if (!current()) return;
      setState(() => _formError = 'Unable to create service order.');
    } finally {
      if (current()) {
        setState(() => _submitting = false);
      }
    }
  }

  bool _stillValidSession() {
    if (!mounted) return false;
    final check = widget.isSessionActive;
    if (check == null) return true;
    return check(widget.sessionGeneration, widget.session.userId);
  }

  Future<void> _openAssignTechnicianSheet(AdvisorOrderSummary order) async {
    final current = _sessionGuard();
    if (_locked || !current()) return;
    setState(() => _working = true);
    try {
      List<TechnicianOption> technicians;
      try {
        technicians = await widget.repository.fetchActiveTechnicians(
          token: widget.session.token,
        );
        if (!current()) return;
      } on ApiException catch (e) {
        if (!mounted || !current()) return;
        _feedback.error(
          SnackBar(
            content: Text(context.errorText(e.message)),
            backgroundColor: CustomerHomeAppearance.of(context).errorFill,
          ),
        );
        return;
      } catch (_) {
        if (!mounted || !current()) return;
        _feedback.error(
          SnackBar(
            content: Text(context.tr('Unable to load active technicians.')),
            backgroundColor: CustomerHomeAppearance.of(context).errorFill,
          ),
        );
        return;
      }

      if (!mounted) return;
      final selected = await showModalBottomSheet<TechnicianOption>(
        context: context,
        showDragHandle: true,
        backgroundColor: CustomerHomeAppearance.of(context).surface,
        builder: (sheetCtx) {
          final theme = Theme.of(sheetCtx);
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    context.tr(
                      'Assign Technician • ${context.id(order.orderNumber)}',
                    ),
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    context.tr(
                      'Select an active technician for this PENDING order.',
                    ),
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  if (technicians.isEmpty)
                    Text(
                      context.tr('No active technicians available.'),
                      style: theme.textTheme.bodySmall,
                    )
                  else
                    ...technicians.map((tech) {
                      final isCurrent =
                          order.assignedTechnician?.employeeId ==
                          tech.employeeId;
                      return ListTile(
                        key: Key('assign_tech_option_${tech.employeeId}'),
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          isCurrent
                              ? Icons.check_circle_rounded
                              : Icons.engineering_outlined,
                          color: isCurrent
                              ? CustomerHomeAppearance.of(context).electricBlue
                              : CustomerHomeAppearance.of(context).accent,
                        ),
                        title: Text(tech.fullName),
                        subtitle: Text(context.tr('@${tech.username}')),
                        trailing: isCurrent
                            ? Text(
                                context.tr('Assigned'),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: CustomerHomeAppearance.of(context)
                                      .accent,
                                  fontWeight: FontWeight.w700,
                                ),
                              )
                            : const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(sheetCtx).pop(tech),
                      );
                    }),
                ],
              ),
            ),
          );
        },
      );

      if (selected == null || !current()) return;

      try {
        final updated = await widget.repository.assignTechnician(
          token: widget.session.token,
          serviceOrderId: order.serviceOrderId,
          technicianId: selected.employeeId,
          nowUtc: _nowUtc,
        );
        if (!mounted || !current()) return;
        setState(() {
          _orders = _orders
              .map(
                (o) => o.serviceOrderId == updated.serviceOrderId ? updated : o,
              )
              .toList();
        });
        _feedback.success(
          SnackBar(
            content: Text(
              context.tr(
                'Assigned ${selected.fullName} to ${context.id(updated.orderNumber)}.',
              ),
            ),
          ),
        );
      } on ApiException catch (e) {
        if (!mounted || !current()) return;
        _feedback.error(
          SnackBar(
            content: Text(context.errorText(e.message)),
            backgroundColor: CustomerHomeAppearance.of(context).errorFill,
          ),
        );
      } catch (_) {
        if (!mounted || !current()) return;
        _feedback.error(
          SnackBar(
            content: Text(context.tr('Unable to assign technician.')),
            backgroundColor: CustomerHomeAppearance.of(context).errorFill,
          ),
        );
      }
    } finally {
      if (current()) setState(() => _working = false);
    }
  }

  void _openEditEtaSheet(AdvisorOrderSummary order) {
    final current = _sessionGuard();
    final presets = _etaPresets();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: CustomerHomeAppearance.of(context).surface,
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.tr(
                    'Pickup Estimate • ${context.id(order.orderNumber)}',
                  ),
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  context.tr(
                    'Service center time (${ApiConfig.serviceCenterTimeZoneLabel})',
                  ),
                  style: Theme.of(sheetContext).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                ...presets.map(
                  (preset) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.schedule_rounded,
                      color: CustomerHomeAppearance.of(context).accent,
                    ),
                    title: Text(context.tr(preset.label)),
                    onTap: () async {
                      Navigator.of(sheetContext).pop();
                      if (!current()) return;
                      await _updateOrderEta(
                        order.serviceOrderId,
                        preset.utcIso,
                      );
                    },
                  ),
                ),
                const Divider(),
                ListTile(
                  key: const Key('clear_order_eta_option'),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.event_busy_outlined,
                    color: CustomerHomeAppearance.of(context).warning,
                  ),
                  title: Text(
                    context.tr('Clear pickup estimate (No estimate yet)'),
                  ),
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    if (!current()) return;
                    await _updateOrderEta(order.serviceOrderId, null);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _updateOrderEta(int orderId, String? utcIso) async {
    final current = _sessionGuard();
    if (_locked || !current()) return;
    setState(() => _working = true);
    try {
      final updated = await widget.repository.updateEstimatedCompletion(
        token: widget.session.token,
        serviceOrderId: orderId,
        estimatedCompletionUtcIso: utcIso,
        nowUtc: _nowUtc,
      );
      if (!mounted || !current()) return;
      setState(() {
        _orders = _orders
            .map(
              (o) => o.serviceOrderId == updated.serviceOrderId ? updated : o,
            )
            .toList();
      });
      _feedback.success(
        SnackBar(
          content: Text(
            context.tr(
              updated.estimatedCompletionLabel != null
                  ? '${context.id(updated.orderNumber)} pickup updated to ${updated.estimatedCompletionLabel}.'
                  : '${context.id(updated.orderNumber)} pickup estimate cleared.',
            ),
          ),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted || !current()) return;
      _feedback.error(
        SnackBar(
          content: Text(context.errorText(e.message)),
          backgroundColor: CustomerHomeAppearance.of(context).errorFill,
        ),
      );
    } finally {
      if (current()) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final presets = _etaPresets();

    final compactTitle =
        MediaQuery.sizeOf(context).width < 375 ||
        MediaQuery.textScalerOf(context).scale(14) > 18;
    return ScaffoldMessenger(
      key: _feedback.key,
      child: Scaffold(
        appBar: AppBar(
          title: compactTitle ? null : Text(context.tr('Advisor Intake')),
          bottom: compactTitle
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(52),
                  child: Container(
                    height: 52,
                    alignment: AlignmentDirectional.centerStart,
                    padding: const EdgeInsetsDirectional.only(
                      start: 16,
                      end: 16,
                    ),
                    child: Text(
                      context.tr('Advisor Intake'),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                )
              : null,
          actions: [
            const AppearanceButton(),
            IconButton(
              key: const Key('advisor_refresh_button'),
              tooltip: context.tr('Refresh'),
              onPressed: _loading || _submitting || _working || _fetching
                  ? null
                  : _loadData,
              icon: const Icon(Icons.refresh_rounded),
            ),
            IconButton(
              key: const Key('advisor_sign_out_button'),
              onPressed: widget.onSignOut,
              tooltip: context.tr('Sign Out'),
              icon: const Icon(Icons.logout_rounded),
            ),
          ],
        ),
        body: RefreshSurface(
          refreshing: _hasData && _loading,
          error: _hasData ? _loadError : null,
          onRetry: () => _loadData(),
          child: SingleChildScrollView(
            key: const Key('advisor_intake_scroll_view'),
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  context.tr(
                    'Signed in as ${widget.session.fullName} • Center TZ: ${ApiConfig.serviceCenterTimeZoneLabel}',
                  ),
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                if (_loading && !_hasData)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: CustomerHomeAppearance.of(context).accent,
                      ),
                    ),
                  )
                else if (!_hasData && _loadError != null)
                  Container(
                    decoration: BoxDecoration(
                      color: CustomerHomeAppearance.of(context).surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: CustomerHomeAppearance.of(context).border,
                      ),
                      boxShadow: CustomerHomeAppearance.of(context).cardShadows,
                    ),
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr('Could not load intake data'),
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          context.errorText(_loadError!),
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 14),
                        FilledButton(
                          onPressed: _loadData,
                          child: Text(context.tr('Try Again')),
                        ),
                      ],
                    ),
                  )
                else ...[
                  OutlinedButton(
                    key: const Key('advisor_appointments'),
                    onPressed: _locked
                        ? null
                        : () {
                            setState(() => _expanded = !_expanded);
                            if (_expanded) _fetchBookings();
                          },
                    child: Text(
                      context.tr(
                        _expanded ? 'Hide appointments' : 'Booked appointments',
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_lastCreatedMessage != null) ...[
                    Container(
                      key: const Key('advisor_created_banner'),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: CustomerHomeAppearance.of(context).electricBlue
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: CustomerHomeAppearance.of(context).border,
                        ),
                      ),
                      child: Text(
                        context.tr(_lastCreatedMessage!),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: CustomerHomeAppearance.of(context).accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_expanded) ...[
                    if (_fetching && _appointments.isEmpty)
                      const LinearProgressIndicator(),
                    if (_appointmentError != null) ...[
                      Text(context.errorText(_appointmentError!)),
                      TextButton(
                        onPressed: _writing || _loading ? null : _fetchBookings,
                        child: Text(context.tr('Retry appointments')),
                      ),
                    ],
                    if (!_fetching &&
                        _appointmentError == null &&
                        !_appointments.any(
                          (a) =>
                              a['status'] == 'BOOKED' &&
                              a['convertedServiceOrderId'] == null,
                        ))
                      Text(context.tr('No booked appointments.'))
                    else
                      for (final booking in _appointments)
                        if (booking['status'] == 'BOOKED' &&
                            booking['convertedServiceOrderId'] == null)
                          BookedAppointmentCard(
                            booking: booking,
                            nowUtc: _nowUtc,
                            onCheckIn: _locked || _appointmentError != null
                                ? null
                                : () => _act(booking: booking),
                          ),
                    const SizedBox(height: 12),
                  ],
                  Container(
                    decoration: BoxDecoration(
                      color: CustomerHomeAppearance.of(context).surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: CustomerHomeAppearance.of(context).border,
                      ),
                      boxShadow: CustomerHomeAppearance.of(context).cardShadows,
                    ),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.car_repair_rounded,
                              color: CustomerHomeAppearance.of(context).accent,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                context.tr('Walk-In Vehicle Check-In'),
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          context.tr(
                            'Creates a Pending order (estimate approval remains unset).',
                          ),
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          children: [
                            TextButton.icon(
                              onPressed: _locked
                                  ? null
                                  : () => _openIntake(IntakeAction.find),
                              icon: const Icon(Icons.search),
                              label: Text(context.tr('Find customer')),
                            ),
                            TextButton.icon(
                              onPressed: _locked
                                  ? null
                                  : () => _openIntake(IntakeAction.register),
                              icon: const Icon(Icons.person_add_outlined),
                              label: Text(context.tr('Register customer')),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<AdvisorCustomerOption>(
                          key: const Key('advisor_customer_dropdown'),
                          initialValue: _selectedCustomer,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: context.tr('Customer'),
                            border: OutlineInputBorder(),
                          ),
                          items: _customers
                              .map(
                                (c) => DropdownMenuItem(
                                  value: c,
                                  child: Text(
                                    context.tr(
                                      c.username != null
                                          ? '${c.fullName} (${c.username})'
                                          : '${c.fullName} (#${c.customerId})',
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: _locked ? null : _onCustomerChanged,
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          children: [
                            TextButton.icon(
                              onPressed: _locked || _selectedCustomer == null
                                  ? null
                                  : () => _openIntake(IntakeAction.vehicle),
                              icon: const Icon(Icons.add),
                              label: Text(context.tr('Add vehicle')),
                            ),
                            if (_selectedCustomer case final owner?) ...[
                              TextButton(
                                onPressed: _locked
                                    ? null
                                    : () => _openIntake(IntakeAction.edit),
                                child: Text(context.tr('Edit customer')),
                              ),
                              TextButton(
                                onPressed: _locked
                                    ? null
                                    : () =>
                                          _openIntake(IntakeAction.deactivate),
                                style: TextButton.styleFrom(
                                  foregroundColor: CustomerHomeAppearance.of(
                                    context,
                                  ).error,
                                ),
                                child: Text(context.tr('Deactivate')),
                              ),
                              if (owner.hasLogin)
                                TextButton(
                                  onPressed: _locked
                                      ? null
                                      : () => _openOwnerActivation(
                                          recovery: true,
                                        ),
                                  child: Text(
                                    context.tr('Owner password reset'),
                                  ),
                                ),
                              if (_selectedVehicle != null) ...[
                                TextButton(
                                  onPressed: _locked
                                      ? null
                                      : () => _vehicleAction(false),
                                  child: Text(context.tr('Book appointment')),
                                ),
                                TextButton(
                                  onPressed: _locked
                                      ? null
                                      : () => _vehicleAction(true),
                                  child: Text(context.tr('Vehicle history')),
                                ),
                              ],
                            ],
                          ],
                        ),
                        if (widget.session.role == UserRole.serviceAdvisor &&
                            (_selectedCustomer?.canActivate ?? false))
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: TextButton.icon(
                              key: const Key('advisor_open_owner_activation'),
                              onPressed: _locked ? null : _openOwnerActivation,
                              icon: const Icon(Icons.key_outlined),
                              label: Text(
                                context.tr('Generate owner activation code'),
                              ),
                            ),
                          ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<AdvisorVehicleOption>(
                          key: const Key('advisor_vehicle_dropdown'),
                          initialValue: _selectedVehicle,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: context.tr('Vehicle'),
                            border: OutlineInputBorder(),
                          ),
                          items: (_selectedCustomer?.vehicles ?? const [])
                              .map(
                                (v) => DropdownMenuItem(
                                  value: v,
                                  child: Text(
                                    context.arabic
                                        ? v.displayLabel.replaceAll(
                                            v.plateNumber,
                                            context.id(v.plateNumber),
                                          )
                                        : v.displayLabel,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: _locked ? null : _onVehicleChanged,
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          key: const Key('advisor_odometer_field'),
                          enabled: !_submitting,
                          controller: _odometerController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: context.tr('Odometer (km)'),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          key: const Key('advisor_problem_field'),
                          enabled: !_submitting,
                          controller: _problemController,
                          maxLines: 2,
                          decoration: InputDecoration(
                            labelText: context.tr('Reported Problem *'),
                            hintText: context.tr(
                              'Describe the issue reported by the customer',
                            ),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          key: const Key('advisor_findings_field'),
                          enabled: !_submitting,
                          controller: _findingsController,
                          decoration: InputDecoration(
                            labelText: context.tr(
                              'Advisor Findings (Internal, Optional)',
                            ),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          context.tr(
                            'Pickup Estimate (${ApiConfig.serviceCenterTimeZoneLabel}, Optional)',
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            ...presets.map((p) {
                              final selected = _selectedEtaUtcIso == p.utcIso;
                              return ChoiceChip(
                                key: Key('intake_eta_chip_${p.label}'),
                                label: Text(context.tr(p.label)),
                                selected: selected,
                                onSelected: _locked
                                    ? null
                                    : (isSelected) {
                                        setState(() {
                                          if (isSelected) {
                                            _selectedEtaUtcIso = p.utcIso;
                                            _selectedEtaDisplay = p.label;
                                          } else {
                                            _selectedEtaUtcIso = null;
                                            _selectedEtaDisplay = null;
                                          }
                                        });
                                      },
                              );
                            }),
                          ],
                        ),
                        if (_selectedEtaDisplay != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            context.tr('Selected pickup: $_selectedEtaDisplay'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: CustomerHomeAppearance.of(context).accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        if (_formError != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            key: const Key('advisor_form_error'),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: CustomerHomeAppearance.of(context)
                                  .errorSurface,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              context.errorText(_formError!),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: CustomerHomeAppearance.of(context).error,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: CustomerHomeAppearance.of(context)
                                .ctaGradient,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: CustomerHomeAppearance.of(context)
                                .ctaShadows,
                          ),
                          child: FilledButton(
                            key: const Key('advisor_create_order_button'),
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              surfaceTintColor: Colors.transparent,
                            ),
                            onPressed: _locked ? null : _submitIntake,
                            child: _submitting
                                ? SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: CustomerHomeAppearance.of(context)
                                          .onAction,
                                    ),
                                  )
                                : Text(context.tr('Create Pending Order')),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    context.tr('Service Orders'),
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  ..._orders.map(
                    (order) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Container(
                        key: Key('advisor_order_card_${order.serviceOrderId}'),
                        decoration: BoxDecoration(
                          color: CustomerHomeAppearance.of(context).surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: CustomerHomeAppearance.of(context).border,
                          ),
                          boxShadow: CustomerHomeAppearance.of(context)
                              .cardShadows,
                        ),
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 10,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                StatusBadge(status: order.status),
                                Text(
                                  context.id(order.orderNumber),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: CustomerHomeAppearance.of(context)
                                        .accent,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              context.tr(
                                '${order.customerName} • ${order.vehicleName} (${context.id(order.plateNumber)})',
                              ),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              context.tr(
                                'Pickup: ${order.estimatedCompletionLabel ?? 'No pickup estimate yet'}',
                              ),
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              context.tr(
                                'Technician: ${order.assignedTechnician?.fullName ?? 'Unassigned'}',
                              ),
                              key: Key(
                                'advisor_order_tech_${order.serviceOrderId}',
                              ),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: order.assignedTechnician != null
                                    ? CustomerHomeAppearance.of(context).accent
                                    : theme.textTheme.bodySmall?.color,
                                fontWeight: order.assignedTechnician != null
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                            if (const {
                              JobStatus.pending,
                              JobStatus.inService,
                              JobStatus.waitingForParts,
                            }.contains(order.status))
                              TextButton(
                                key: Key(
                                  'cancel_order_${order.serviceOrderId}',
                                ),
                                onPressed: _locked
                                    ? null
                                    : () => _act(order: order),
                                child: Text(
                                  context.tr('Cancel Order'),
                                  style: TextStyle(
                                    color: theme.colorScheme.error,
                                  ),
                                ),
                              ),
                            if (order.canEditEta ||
                                order.canEditEstimate ||
                                order.canAssignTechnician ||
                                order.canAccessInvoiceHandover ||
                                order.status == JobStatus.inService ||
                                order.status == JobStatus.waitingForParts) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  if (order.canAccessInvoiceHandover)
                                    FilledButton.tonalIcon(
                                      key: Key(
                                        'advisor_invoice_handover_${order.serviceOrderId}',
                                      ),
                                      onPressed: _locked
                                          ? null
                                          : () {
                                              Navigator.of(context)
                                                  .push<void>(
                                                    MaterialPageRoute(
                                                      builder: (_) => AdvisorInvoiceHandoverScreen(
                                                        serviceOrderId: order
                                                            .serviceOrderId,
                                                        orderNumber:
                                                            order.orderNumber,
                                                        initialStatus:
                                                            order.status,
                                                        initialFinalCost:
                                                            order.finalCost,
                                                        session: widget.session,
                                                        sessionGeneration: widget
                                                            .sessionGeneration,
                                                        repository:
                                                            widget.repository,
                                                        isSessionActive: widget
                                                            .isSessionActive,
                                                        nowUtcProvider: widget
                                                            .nowUtcProvider,
                                                      ),
                                                    ),
                                                  )
                                                  .then((_) {
                                                    if (mounted) _loadData();
                                                  });
                                            },
                                      icon: const Icon(
                                        Icons.receipt_long_outlined,
                                        size: 16,
                                      ),
                                      label: Text(
                                        context.tr(
                                          order.status == JobStatus.delivered
                                              ? 'View Invoice'
                                              : 'Invoice & Handover',
                                        ),
                                      ),
                                    ),
                                  if (order.status == JobStatus.inService ||
                                      order.status == JobStatus.waitingForParts)
                                    FilledButton.tonalIcon(
                                      key: Key(
                                        'advisor_parts_${order.serviceOrderId}',
                                      ),
                                      onPressed: _locked
                                          ? null
                                          : () {
                                              Navigator.of(context)
                                                  .push<void>(
                                                    MaterialPageRoute(
                                                      builder: (_) => AdvisorPartsScreen(
                                                        serviceOrderId: order
                                                            .serviceOrderId,
                                                        orderNumber:
                                                            order.orderNumber,
                                                        session: widget.session,
                                                        sessionGeneration: widget
                                                            .sessionGeneration,
                                                        repository:
                                                            widget.repository,
                                                        isSessionActive: widget
                                                            .isSessionActive,
                                                      ),
                                                    ),
                                                  )
                                                  .then((_) {
                                                    if (mounted) _loadData();
                                                  });
                                            },
                                      icon: const Icon(
                                        Icons.inventory_2_outlined,
                                        size: 16,
                                      ),
                                      label: Text(context.tr('Parts')),
                                    ),
                                  if (order.canAssignTechnician)
                                    FilledButton.tonalIcon(
                                      key: Key(
                                        'advisor_assign_tech_${order.serviceOrderId}',
                                      ),
                                      onPressed: _locked
                                          ? null
                                          : () => _openAssignTechnicianSheet(
                                              order,
                                            ),
                                      icon: const Icon(
                                        Icons.engineering_outlined,
                                        size: 16,
                                      ),
                                      label: Text(
                                        context.tr(
                                          order.assignedTechnician == null
                                              ? 'Assign Tech'
                                              : 'Reassign Tech',
                                        ),
                                      ),
                                    ),
                                  if (order.canEditEstimate)
                                    FilledButton.tonalIcon(
                                      key: Key(
                                        'advisor_edit_estimate_${order.serviceOrderId}',
                                      ),
                                      onPressed: _locked
                                          ? null
                                          : () {
                                              Navigator.of(context)
                                                  .push<void>(
                                                    MaterialPageRoute(
                                                      builder: (_) =>
                                                          AdvisorEstimateScreen(
                                                            serviceOrderId: order
                                                                .serviceOrderId,
                                                            orderNumber: order
                                                                .orderNumber,
                                                            session:
                                                                widget.session,
                                                            sessionGeneration:
                                                                widget
                                                                    .sessionGeneration,
                                                            repository: widget
                                                                .repository,
                                                            isSessionActive: widget
                                                                .isSessionActive,
                                                          ),
                                                    ),
                                                  )
                                                  .then((_) {
                                                    if (mounted) _loadData();
                                                  });
                                            },
                                      icon: const Icon(
                                        Icons.receipt_long_outlined,
                                        size: 16,
                                      ),
                                      label: Text(context.tr('Estimate')),
                                    ),
                                  if (order.canEditEta)
                                    OutlinedButton.icon(
                                      key: Key(
                                        'advisor_edit_eta_${order.serviceOrderId}',
                                      ),
                                      onPressed: _locked
                                          ? null
                                          : () => _openEditEtaSheet(order),
                                      icon: const Icon(
                                        Icons.schedule_rounded,
                                        size: 16,
                                      ),
                                      label: Text(
                                        context.tr('Set / Clear ETA'),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

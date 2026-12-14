import '../styles/strings.dart';

import 'package:flutter/material.dart';

import '../components/status_badge.dart';
import '../components/workshop_customer_widgets.dart';
import '../storage/auth_repository.dart';
import '../storage/service_order_repository.dart';
import '../styles/customer_home_appearance.dart';
import 'service_details_screen.dart';

/// Live Customer Services (FR-03 Appointment Booking) tab view.
class CustomerServicesTab extends StatefulWidget {
  const CustomerServicesTab({
    super.key,
    required this.session,
    required this.sessionGeneration,
    required this.repository,
    this.isSessionActive,
    this.refreshRevision = 0,
    this.advisorVehicle,
    this.onBooked,
  });

  final Map<String, dynamic>? advisorVehicle;
  final VoidCallback? onBooked;
  final int refreshRevision;
  final AuthSession session;
  final int sessionGeneration;
  final ServiceOrderRepository repository;
  final bool Function(int generation, int userId)? isSessionActive;

  @override
  State<CustomerServicesTab> createState() => _CustomerServicesTabState();
}

class _CustomerServicesTabState extends State<CustomerServicesTab> {
  final TextEditingController _problemController = TextEditingController();
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  String? _banner;
  List<Map<String, dynamic>> _vehicles = const [];
  List<Map<String, dynamic>> _serviceTypes = const [];
  List<Map<String, dynamic>> _appointments = const [];
  int? _selectedVehicleId;
  final Set<int> _selectedServiceIds = {};
  DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));
  TimeOfDay _selectedTime = const TimeOfDay(hour: 10, minute: 0);

  bool _stillValid() {
    if (!mounted) return false;
    final fn = widget.isSessionActive;
    return fn == null || fn(widget.sessionGeneration, widget.session.userId);
  }

  @override
  void didUpdateWidget(covariant CustomerServicesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshRevision != widget.refreshRevision &&
        !_loading &&
        !_submitting) {
      _load();
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _problemController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!_stillValid()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        if (widget.advisorVehicle case final v?)
          Future.value([v])
        else
          widget.repository.fetchCustomerVehicles(token: widget.session.token),
        widget.repository.fetchActiveServiceTypes(token: widget.session.token),
        if (widget.advisorVehicle != null)
          Future.value(<Map<String, dynamic>>[])
        else
          widget.repository.fetchAppointments(token: widget.session.token),
      ]);
      if (!_stillValid()) return;
      final vehicles = results[0];
      setState(() {
        _vehicles = vehicles;
        _serviceTypes = results[1];
        _appointments = results[2];
        if (!vehicles.any((v) => v['vehicleId'] == _selectedVehicleId)) {
          _selectedVehicleId = vehicles.isEmpty
              ? null
              : (vehicles.first['vehicleId'] as num).toInt();
        }
        _selectedServiceIds.retainAll(
          _serviceTypes.map((st) => st['serviceTypeId'] as int),
        );
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!_stillValid()) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!_stillValid()) return;
      setState(() {
        _error = 'Unable to load booking options.';
        _loading = false;
      });
    }
  }

  Future<void> _book() async {
    if (_loading ||
        _submitting ||
        !_stillValid() ||
        _selectedVehicleId == null) {
      return;
    }
    final problem = _problemController.text.trim();
    if (_selectedServiceIds.isEmpty) {
      setState(() => _error = 'Select at least one service type.');
      return;
    }
    if (problem.isEmpty) {
      setState(() => _error = 'Describe the issue or service needed.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
      _banner = null;
    });

    final utcIso = ServiceOrderRepository.toServiceCenterUtcIso(
      year: _selectedDate.year,
      month: _selectedDate.month,
      day: _selectedDate.day,
      hour: _selectedTime.hour,
      minute: _selectedTime.minute,
    );

    try {
      final created = await widget.repository.bookAppointment(
        token: widget.session.token,
        vehicleId: _selectedVehicleId!,
        requestedDatetimeIso: utcIso,
        problemDescription: problem,
        serviceTypeIds: _selectedServiceIds.toList(),
      );
      if (!_stillValid()) return;
      _problemController.clear();
      _selectedServiceIds.clear();
      setState(() {
        _banner =
            'Appointment ${created['appointmentNumber']} booked successfully.';
        _submitting = false;
      });
      widget.onBooked?.call();
      await _load();
    } on ApiException catch (e) {
      if (!_stillValid()) return;
      setState(() {
        _error = e.message;
        _submitting = false;
      });
    } catch (_) {
      if (!_stillValid()) return;
      setState(() {
        _error = 'Unable to book appointment.';
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading && _vehicles.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: CircularProgressIndicator(
            color: CustomerHomeAppearance.of(context).accent,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_banner != null) ...[
          _statusCard(
            context,
            bg: CustomerHomeAppearance.of(context).emeraldBg,
            border: CustomerHomeAppearance.of(context).emeraldBorder,
            fg: CustomerHomeAppearance.of(context).emeraldFg,
            text: _banner!,
            key: const Key('customer_booking_banner'),
          ),
          const SizedBox(height: 12),
        ],
        if (_error != null) ...[
          _statusCard(
            context,
            bg: CustomerHomeAppearance.of(context).errorSurface,
            border: CustomerHomeAppearance.of(context).cancelledBorder,
            fg: CustomerHomeAppearance.of(context).error,
            text: context.errorText(_error!),
          ),
          const SizedBox(height: 12),
        ],
        _whiteCard(
          context,
          key: const Key('customer_book_service_card'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _CustomerSectionHeading(
                icon: Icons.event_available_outlined,
                title: 'Book Service Appointment',
                subtitle: 'Choose your vehicle, work and visit time.',
              ),
              const SizedBox(height: 12),
              if (_vehicles.isEmpty)
                Text(
                  context.tr(
                    'Ask your service advisor to register your vehicle before booking an appointment.',
                  ),
                  style: theme.textTheme.bodySmall,
                )
              else ...[
                const _BookingStep(number: '01', title: 'Vehicle'),
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  key: const Key('booking_vehicle_dropdown'),
                  initialValue: _selectedVehicleId,
                  decoration: InputDecoration(
                    labelText: context.tr('Vehicle'),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: _vehicles
                      .map(
                        (v) => DropdownMenuItem<int>(
                          value: (v['vehicleId'] as num).toInt(),
                          child: Text(
                            context.tr(
                              MediaQuery.textScalerOf(context).scale(14) > 18
                                  ? context.id(v['plateNumber'] as String)
                                  : '${v['modelYear']} ${v['make']} ${v['model']} (${context.id(v['plateNumber'] as String)})',
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: _submitting || _loading
                      ? null
                      : (val) => setState(() => _selectedVehicleId = val),
                ),
                const SizedBox(height: 10),
                const _BookingStep(number: '02', title: 'Requested services'),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: _serviceTypes.map((st) {
                    final sid = (st['serviceTypeId'] as num).toInt();
                    final selected = _selectedServiceIds.contains(sid);
                    return FilterChip(
                      key: Key('booking_service_chip_$sid'),
                      label: Text(context.tr(st['name'] as String)),
                      selected: selected,
                      onSelected: _submitting || _loading
                          ? null
                          : (on) {
                              setState(() {
                                if (on) {
                                  _selectedServiceIds.add(sid);
                                } else {
                                  _selectedServiceIds.remove(sid);
                                }
                              });
                            },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                const _BookingStep(number: '03', title: 'Visit date and time'),
                WorkshopFactStrip(
                  key: const Key('booking_visit_tiles'),
                  facts: [
                    WorkshopFact(
                      Icons.calendar_today_outlined,
                      'Date',
                      '${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}',
                      isAction: true,
                      onTap: _submitting
                          ? null
                          : () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _selectedDate,
                                firstDate: DateTime.now(),
                                lastDate: DateTime.now().add(
                                  const Duration(days: 90),
                                ),
                              );
                              if (picked != null && mounted) {
                                setState(() => _selectedDate = picked);
                              }
                            },
                    ),
                    WorkshopFact(
                      Icons.schedule_rounded,
                      'Time',
                      _selectedTime.format(context),
                      isAction: true,
                      onTap: _submitting
                          ? null
                          : () async {
                              final picked = await showTimePicker(
                                context: context,
                                initialTime: _selectedTime,
                              );
                              if (picked != null && mounted) {
                                setState(() => _selectedTime = picked);
                              }
                            },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('booking_problem_field'),
                  enabled: !_submitting,
                  controller: _problemController,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: context.tr('Problem description / notes'),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  key: const Key('booking_submit_button'),
                  onPressed: _loading || _submitting ? null : _book,
                  style: FilledButton.styleFrom(
                    backgroundColor: CustomerHomeAppearance.of(context)
                        .actionFill,
                    foregroundColor: CustomerHomeAppearance.of(context)
                        .onAction,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  child: Text(
                    context.tr(_submitting ? 'Booking...' : 'Book Service'),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (_appointments.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            context.tr('Your Appointments'),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          for (final a in _appointments) ...[
            _whiteCard(
              context,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        context.id(a['appointmentNumber'] as String),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: CustomerHomeAppearance.of(context).accent,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        context.tr(a['status'] as String),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.tr(
                      '${a['vehicleName']} • ${context.id(a['plateNumber'] as String)}',
                    ),
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    a['problemDescription'] as String,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }
}

/// Live Customer Vehicles (FR-15) tab view.
class CustomerVehiclesTab extends StatefulWidget {
  const CustomerVehiclesTab({
    super.key,
    required this.session,
    required this.sessionGeneration,
    required this.repository,
    required this.onSelectVehicleForHistory,
    this.isSessionActive,
    this.refreshRevision = 0,
  });

  final int refreshRevision;
  final AuthSession session;
  final int sessionGeneration;
  final ServiceOrderRepository repository;
  final void Function(int vehicleId) onSelectVehicleForHistory;
  final bool Function(int generation, int userId)? isSessionActive;

  @override
  State<CustomerVehiclesTab> createState() => _CustomerVehiclesTabState();
}

class _CustomerVehiclesTabState extends State<CustomerVehiclesTab> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _vehicles = const [];

  bool _stillValid() {
    if (!mounted) return false;
    final fn = widget.isSessionActive;
    return fn == null || fn(widget.sessionGeneration, widget.session.userId);
  }

  @override
  void didUpdateWidget(covariant CustomerVehiclesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshRevision != widget.refreshRevision && !_loading) {
      _load();
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!_stillValid()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.repository.fetchCustomerVehicles(
        token: widget.session.token,
      );
      if (!_stillValid()) return;
      setState(() {
        _vehicles = list;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!_stillValid()) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!_stillValid()) return;
      setState(() {
        _error = 'Unable to load your vehicles.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: CircularProgressIndicator(
            color: CustomerHomeAppearance.of(context).accent,
          ),
        ),
      );
    }
    if (_error != null) {
      return _statusCard(
        context,
        bg: CustomerHomeAppearance.of(context).errorSurface,
        border: CustomerHomeAppearance.of(context).cancelledBorder,
        fg: CustomerHomeAppearance.of(context).error,
        text: context.errorText(_error!),
      );
    }
    if (_vehicles.isEmpty) {
      return _whiteCard(
        context,
        child: Text(
          context.tr(
            'No vehicles are registered to your profile yet. Ask your service advisor to add your vehicle.',
          ),
          style: theme.textTheme.bodySmall,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.tr('Your Vehicles'), style: theme.textTheme.titleMedium),
        const SizedBox(height: 10),
        for (final v in _vehicles) ...[
          _whiteCard(
            context,
            key: Key('customer_vehicle_card_${v['vehicleId']}'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('${v['modelYear']} ${v['make']} ${v['model']}'),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      context.id(v['plateNumber'] as String),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: CustomerHomeAppearance.of(context).accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      context.tr('${v['currentOdometerKm']} km'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      v['orderCount'] == 1
                          ? (context.arabic
                                ? 'أمر صيانة واحد'
                                : '1 service order')
                          : context.tr('${v['orderCount']} service orders'),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  key: Key('vehicle_view_history_${v['vehicleId']}'),
                  onPressed: () => widget.onSelectVehicleForHistory(
                    (v['vehicleId'] as num).toInt(),
                  ),
                  icon: const Icon(Icons.history_rounded, size: 16),
                  label: Text(context.tr('View Maintenance History')),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

/// Live Customer Maintenance History (FR-15) tab view.
class CustomerHistoryTab extends StatefulWidget {
  const CustomerHistoryTab({
    super.key,
    required this.session,
    required this.sessionGeneration,
    required this.repository,
    this.advisorVehicle,
    this.initialVehicleId,
    this.isSessionActive,
    this.refreshRevision = 0,
  });

  final int refreshRevision;
  final AuthSession session;
  final int sessionGeneration;
  final ServiceOrderRepository repository;
  final Map<String, dynamic>? advisorVehicle;
  final int? initialVehicleId;
  final bool Function(int generation, int userId)? isSessionActive;

  @override
  State<CustomerHistoryTab> createState() => _CustomerHistoryTabState();
}

class _CustomerHistoryTabState extends State<CustomerHistoryTab> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _vehicles = const [];
  int? _selectedVehicleId;
  List<Map<String, dynamic>> _history = const [];
  String _currency = 'EGP';

  bool _stillValid() {
    if (!mounted) return false;
    final fn = widget.isSessionActive;
    return fn == null || fn(widget.sessionGeneration, widget.session.userId);
  }

  @override
  void didUpdateWidget(covariant CustomerHistoryTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshRevision != widget.refreshRevision && !_loading) {
      _loadVehiclesAndHistory();
    }
  }

  @override
  void initState() {
    super.initState();
    _selectedVehicleId = widget.initialVehicleId;
    _loadVehiclesAndHistory();
  }

  Future<void> _loadVehiclesAndHistory() async {
    if (!_stillValid()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final vehicles = widget.advisorVehicle != null
          ? [widget.advisorVehicle!]
          : await widget.repository.fetchCustomerVehicles(
              token: widget.session.token,
            );
      if (!_stillValid()) return;
      final vid = vehicles.any((v) => v['vehicleId'] == _selectedVehicleId)
          ? _selectedVehicleId
          : (vehicles.isNotEmpty
                ? (vehicles.first['vehicleId'] as num).toInt()
                : null);
      List<Map<String, dynamic>> history = const [];
      String currency = 'EGP';
      if (vid != null) {
        final h = await widget.repository.fetchVehicleHistory(
          token: widget.session.token,
          vehicleId: vid,
        );
        if (!_stillValid()) return;
        history = (h['history'] as List<dynamic>).cast<Map<String, dynamic>>();
        currency = (h['currency'] as String?) ?? 'EGP';
      }
      setState(() {
        _vehicles = vehicles;
        _selectedVehicleId = vid;
        _history = history;
        _currency = currency;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!_stillValid()) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!_stillValid()) return;
      setState(() {
        _error = 'Unable to load maintenance history.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: CircularProgressIndicator(
            color: CustomerHomeAppearance.of(context).accent,
          ),
        ),
      );
    }
    if (_error != null) {
      return _statusCard(
        context,
        bg: CustomerHomeAppearance.of(context).errorSurface,
        border: CustomerHomeAppearance.of(context).cancelledBorder,
        fg: CustomerHomeAppearance.of(context).error,
        text: context.errorText(_error!),
      );
    }
    if (_vehicles.isEmpty) {
      return _whiteCard(
        context,
        child: Text(
          context.tr('No maintenance history yet.'),
          style: theme.textTheme.bodySmall,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _CustomerSectionHeading(
          icon: Icons.history_rounded,
          title: 'Maintenance History',
          subtitle: 'Past workshop visits and their records.',
        ),
        const SizedBox(height: 10),
        if (_vehicles.length > 1) ...[
          DropdownButtonFormField<int>(
            isExpanded: true,
            initialValue: _selectedVehicleId,
            decoration: InputDecoration(
              labelText: context.tr('Vehicle'),
              border: OutlineInputBorder(),
              isDense: true,
            ),
            items: _vehicles
                .map(
                  (v) => DropdownMenuItem<int>(
                    value: (v['vehicleId'] as num).toInt(),
                    child: Text(
                      context.tr(
                        MediaQuery.textScalerOf(context).scale(14) > 18
                            ? context.id(v['plateNumber'] as String)
                            : '${v['modelYear']} ${v['make']} ${v['model']} (${context.id(v['plateNumber'] as String)})',
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: (val) {
              if (val != null) {
                _selectedVehicleId = val;
                _loadVehiclesAndHistory();
              }
            },
          ),
          const SizedBox(height: 12),
        ],
        if (_history.isEmpty)
          _whiteCard(
            context,
            child: Text(
              context.tr('No past service orders recorded for this vehicle.'),
              style: theme.textTheme.bodySmall,
            ),
          )
        else
          for (final item in _history) ...[
            _HistoryTimelineEntry(
              child: _whiteCard(
                context,
                key: Key('history_order_card_${item['serviceOrderId']}'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusBadge(
                          status: ServiceOrderRepository.parseStatus(
                            item['status'] as String,
                          ),
                        ),
                        Text(
                          context.id(item['orderNumber'] as String),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: CustomerHomeAppearance.of(context).accent,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    WorkshopFactStrip(
                      facts: [
                        if (item['odometerInKm'] is num)
                          WorkshopFact(
                            Icons.speed_rounded,
                            'Odometer',
                            formatWorkshopDistance(
                              (item['odometerInKm'] as num).toInt(),
                            ),
                          ),
                        if (item['finalCost'] != null)
                          WorkshopFact(
                            Icons.receipt_long_outlined,
                            'Final cost',
                            ServiceOrderRepository.formatCurrency(
                              item['finalCost'] as String,
                              _currency,
                            ),
                          ),
                      ],
                    ),
                    if ((item['services'] as List<dynamic>).isNotEmpty) ...[
                      const SizedBox(height: 6),
                      for (final s in item['services'] as List<dynamic>)
                        Text(
                          context.tr(
                            '• ${context.tr(s['name'] as String)} (x${s['quantity']})',
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: CustomerHomeAppearance.of(context).text,
                          ),
                        ),
                    ],
                    if ((item['parts'] as List<dynamic>).isNotEmpty) ...[
                      const SizedBox(height: 4),
                      for (final p in item['parts'] as List<dynamic>)
                        Text(
                          context.tr(
                            '• Part: ${p['name']} (x${p['quantityUsed']})',
                          ),
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                    const SizedBox(height: 8),
                    OutlinedButton(
                      key: Key(
                        'history_open_details_${item['serviceOrderId']}',
                      ),
                      onPressed: () {
                        Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => ServiceDetailsScreen(
                              serviceOrderId: (item['serviceOrderId'] as num)
                                  .toInt(),
                              session: widget.session,
                              sessionGeneration: widget.sessionGeneration,
                              repository: widget.repository,
                              isSessionActive: widget.isSessionActive,
                            ),
                          ),
                        );
                      },
                      child: Text(
                        context.tr(
                          item['hasInvoice'] == true
                              ? 'View Invoice & Details'
                              : 'View Service Details',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

class _CustomerSectionHeading extends StatelessWidget {
  const _CustomerSectionHeading({
    required this.icon,
    required this.title,
    required this.subtitle,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) {
    final p = CustomerHomeAppearance.of(context);
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: p.accentWash,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: p.accent, size: 21),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr(title),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: p.text,
                ),
              ),
              Text(
                context.tr(subtitle),
                style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BookingStep extends StatelessWidget {
  const _BookingStep({required this.number, required this.title});
  final String number;
  final String title;
  @override
  Widget build(BuildContext context) {
    final p = CustomerHomeAppearance.of(context);
    final style = Theme.of(context).textTheme.labelMedium;
    return Padding(
      padding: const EdgeInsets.only(top: 3, bottom: 6),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          Text(
            number,
            style: style?.copyWith(
              color: p.accent,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            context.tr(title),
            style: style?.copyWith(color: p.text, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _HistoryTimelineEntry extends StatelessWidget {
  const _HistoryTimelineEntry({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final p = CustomerHomeAppearance.of(context);
    return Stack(
      children: [
        PositionedDirectional(
          top: 16,
          bottom: 0,
          start: 6,
          child: DecoratedBox(
            decoration: BoxDecoration(color: p.border),
            child: const SizedBox(width: 2),
          ),
        ),
        PositionedDirectional(
          top: 16,
          start: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: p.surface,
              border: Border.all(color: p.accent, width: 2),
            ),
            child: const SizedBox.square(dimension: 12),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 21),
          child: child,
        ),
      ],
    );
  }
}

Widget _whiteCard(BuildContext context, {Key? key, required Widget child}) =>
    WorkshopPanel(key: key, child: child);

Widget _statusCard(
  BuildContext context, {
  Key? key,
  required Color bg,
  required Color border,
  required Color fg,
  required String text,
}) {
  return Container(
    key: key,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: border),
    ),
    child: Text(
      context.tr(text),
      style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 13),
    ),
  );
}

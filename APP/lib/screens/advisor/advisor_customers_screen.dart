import 'package:flutter/material.dart';

import '../../api/drivecare_api.dart';
import '../../api/models.dart';
import '../../app_state.dart';
import '../../data/demo_staff.dart';
import '../../i18n.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../../widgets/workspace_header.dart';
import 'advisor_new_customer_screen.dart';
import 'staff_vehicle_history_screen.dart';

/// FR-01 / FR-03: customer search, editing and booking for the advisor desk.
class AdvisorCustomersScreen extends StatefulWidget {
  const AdvisorCustomersScreen({super.key});

  @override
  State<AdvisorCustomersScreen> createState() => _AdvisorCustomersScreenState();
}

class _AdvisorCustomersScreenState extends State<AdvisorCustomersScreen> {
  bool _loaded = false;
  bool _loading = true;
  String? _error;
  List<StaffCustomer> _customers = const [];
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    _load();
  }

  Future<void> _load() async {
    final state = AppScope.of(context);
    final session = state.sessionGeneration;
    final request = state.requestGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final customers = state.isDemo
          ? DemoStaffData.customers
          : await state.api.searchCustomers(query: _search.text);
      if (!mounted ||
          session != state.sessionGeneration ||
          request != state.requestGeneration) {
        return;
      }
      setState(() => _customers = customers);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = tr(context, 'dataLoadFailed'));
    } finally {
      if (mounted &&
          session == state.sessionGeneration &&
          request == state.requestGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  List<StaffCustomer> get _visible {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return _customers;
    return _customers
        .where(
          (customer) =>
              customer.fullName.toLowerCase().contains(query) ||
              customer.phone.toLowerCase().contains(query) ||
              (customer.email ?? '').toLowerCase().contains(query) ||
              customer.vehicles.any(
                (vehicle) => vehicle.plateNumber.toLowerCase().contains(query),
              ),
        )
        .toList();
  }

  Future<void> _open(StaffCustomer customer) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdvisorCustomerDetailScreen(customer: customer),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _addCustomer() async {
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const AdvisorNewCustomerScreen(),
      ),
    );
    if (added == true && mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          const WorkspaceHeader(
            icon: Icons.groups_rounded,
            title: 'Customers',
            subtitle: 'Customer & fleet management',
            trailing: [LiveBadge()],
          ),
          const SizedBox(height: 14),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            child: TextField(
              key: const Key('customer_search'),
              controller: _search,
              style: context.text.bodyMedium,
              decoration: InputDecoration(
                hintText: tr(context, 'searchOrders'),
                border: InputBorder.none,
                prefixIcon: Icon(Icons.search_rounded, size: 18, color: c.gold),
              ),
            ),
          ),
          const SizedBox(height: 12),
          GoldButton(
            key: const Key('add_customer'),
            label: tr(context, 'addCustomer'),
            icon: Icons.person_add_alt_1_rounded,
            height: 44,
            onTap: _addCustomer,
          ),
          const SizedBox(height: 14),
          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.only(top: 30),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_error != null)
            AppCard(
              child: Row(
                children: [
                  Expanded(child: Text(_error!, style: context.text.bodyMedium)),
                  TextButton(onPressed: _load, child: Text(tr(context, 'retry'))),
                ],
              ),
            )
          else if (_visible.isEmpty)
            AppCard(
              child: Text(tr(context, 'noCustomers'), style: context.text.bodyMedium),
            )
          else
            for (final customer in _visible) ...[
              AppCard(
                key: Key('customer_${customer.customerId}'),
                padding: const EdgeInsets.all(14),
                onTap: () => _open(customer),
                child: Row(
                  children: [
                    IconTile(icon: Icons.person_outline_rounded, size: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(customer.fullName, style: context.text.titleMedium),
                          const SizedBox(height: 2),
                          Text(
                            customer.phone,
                            textDirection: TextDirection.ltr,
                            style: context.text.bodySmall,
                          ),
                          if (customer.vehicles.isNotEmpty)
                            Text(
                              customer.vehicles
                                  .map((vehicle) => vehicle.plateNumber)
                                  .join(' · '),
                              textDirection: TextDirection.ltr,
                              style: context.text.labelSmall,
                            ),
                        ],
                      ),
                    ),
                    StatusBadge(
                      label: tr(
                        context,
                        customer.isActive ? 'activeLabel' : 'inactiveLabel',
                      ),
                      tone: customer.isActive
                          ? BadgeTone.positive
                          : BadgeTone.neutral,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }
}

class AdvisorCustomerDetailScreen extends StatefulWidget {
  const AdvisorCustomerDetailScreen({super.key, required this.customer});

  final StaffCustomer customer;

  @override
  State<AdvisorCustomerDetailScreen> createState() =>
      _AdvisorCustomerDetailScreenState();
}

class _AdvisorCustomerDetailScreenState
    extends State<AdvisorCustomerDetailScreen> {
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _address;
  late final TextEditingController _problem;
  bool _busy = false;
  bool _active = true;
  int? _vehicleId;
  int? _serviceTypeId;
  List<ServiceType> _serviceTypes = const [];

  @override
  void initState() {
    super.initState();
    final customer = widget.customer;
    _name = TextEditingController(text: customer.fullName);
    _phone = TextEditingController(text: customer.phone);
    _email = TextEditingController(text: customer.email ?? '');
    _address = TextEditingController(text: customer.address ?? '');
    _problem = TextEditingController();
    _active = customer.isActive;
    _vehicleId = customer.vehicles.isEmpty
        ? null
        : customer.vehicles.first.vehicleId;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadServiceTypes();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    _problem.dispose();
    super.dispose();
  }

  Future<void> _loadServiceTypes() async {
    final state = AppScope.of(context);
    if (state.isDemo) {
      if (_serviceTypes.isEmpty) {
        setState(
          () => _serviceTypes = const [
            ServiceType(
              serviceTypeId: 1,
              name: 'Oil change',
              priceCents: 85000,
              price: '850.00',
            ),
            ServiceType(
              serviceTypeId: 2,
              name: 'Brake service',
              priceCents: 185000,
              price: '1850.00',
            ),
          ],
        );
      }
      return;
    }
    try {
      final catalogue = await state.api.serviceTypes();
      if (!mounted) return;
      setState(() => _serviceTypes = catalogue.types);
    } catch (_) {
      // Booking can still be sent without a service line only if the server
      // allows it; keep the list empty and disable the button.
    }
  }

  Future<bool> _save() async {
    final state = AppScope.of(context);
    if (state.isDemo) {
      showAppSnack(context, tr(context, 'savedMessage'));
      return true;
    }
    setState(() => _busy = true);
    try {
      await state.api.updateCustomer(
        customerId: widget.customer.customerId,
        fullName: _name.text.trim(),
        phone: _phone.text.trim(),
        email: _email.text.trim(),
        address: _address.text.trim(),
      );
      if (!mounted) return false;
      showAppSnack(context, tr(context, 'savedMessage'));
      return true;
    } on ApiException catch (error) {
      if (!mounted) return false;
      showAppSnack(context, error.message, icon: Icons.error_outline_rounded);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deactivate() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr(context, 'deactivateConfirm')),
        content: Text(widget.customer.fullName),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(tr(context, 'cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              tr(context, 'deactivateAction'),
              style: TextStyle(color: context.colors.danger),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final state = AppScope.of(context);
    if (state.isDemo) {
      setState(() => _active = false);
      showAppSnack(context, tr(context, 'savedMessage'));
      return;
    }
    setState(() => _busy = true);
    try {
      await state.api.deactivateCustomer(widget.customer.customerId);
      if (!mounted) return;
      setState(() => _active = false);
      showAppSnack(context, tr(context, 'savedMessage'));
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _book() async {
    final vehicleId = _vehicleId;
    final serviceTypeId = _serviceTypeId;
    if (vehicleId == null || serviceTypeId == null) {
      showAppSnack(
        context,
        tr(context, 'requiredService'),
        icon: Icons.info_outline_rounded,
      );
      return;
    }
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 60)),
      initialDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 10, minute: 0),
    );
    if (time == null || !mounted) return;
    final when = DateTime(
      picked.year,
      picked.month,
      picked.day,
      time.hour,
      time.minute,
    );
    final state = AppScope.of(context);
    if (state.isDemo) {
      showAppSnack(context, trArgs(context, 'appointmentBooked', {'n': ''}));
      return;
    }
    setState(() => _busy = true);
    try {
      final appointment = await state.api.bookAppointment(
        vehicleId: vehicleId,
        whenUtc: when.toUtc(),
        problemDescription: _problem.text.trim(),
        serviceTypeIds: [serviceTypeId],
      );
      if (!mounted) return;
      showAppSnack(
        context,
        trArgs(context, 'appointmentBooked', {
          'n': appointment.appointmentNumber,
        }),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final customer = widget.customer;
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            PageHeader(
              title: tr(context, 'customerDetails'),
              subtitle: customer.fullName,
            ),
            const SizedBox(height: 16),
            AppCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  TextField(
                    key: const Key('customer_name'),
                    controller: _name,
                    decoration: InputDecoration(hintText: tr(context, 'fullName')),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('customer_phone'),
                    controller: _phone,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(hintText: tr(context, 'phoneNumber')),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _email,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(hintText: tr(context, 'email')),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _address,
                    decoration: InputDecoration(hintText: tr(context, 'address')),
                  ),
                  const SizedBox(height: 10),
                  GoldButton(
                    label: tr(context, 'saveAction'),
                    icon: Icons.save_outlined,
                    height: 44,
                    busy: _busy,
                    onTap: _save,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SectionHeader(title: tr(context, 'vehicleHistory')),
            const SizedBox(height: 8),
            if (customer.vehicles.isEmpty)
              AppCard(
                child: Text(tr(context, 'noVehicles'), style: context.text.bodySmall),
              )
            else
              for (final vehicle in customer.vehicles) ...[
                AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              vehicle.displayName,
                              style: context.text.titleMedium,
                            ),
                          ),
                          StatusBadge(
                            label: tr(context, 'activeLabel'),
                            tone: BadgeTone.positive,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${vehicle.plateNumber}${vehicle.vin == null ? '' : ' · VIN ${vehicle.vin}'}',
                        textDirection: TextDirection.ltr,
                        style: context.text.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => StaffVehicleHistoryScreen(
                              vehicleId: vehicle.vehicleId,
                              title:
                                  '${customer.fullName} · ${vehicle.plateNumber}',
                            ),
                          ),
                        ),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 32),
                        ),
                        child: Text(
                          tr(context, 'viewHistory'),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: c.gold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
            const SizedBox(height: 8),
            SectionHeader(title: tr(context, 'newBooking')),
            const SizedBox(height: 8),
            AppCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      key: const Key('booking_vehicle'),
                      isExpanded: true,
                      value: _vehicleId,
                      dropdownColor: c.surface,
                      hint: Text(tr(context, 'vehicleLabel')),
                      items: [
                        for (final vehicle in customer.vehicles)
                          DropdownMenuItem(
                            value: vehicle.vehicleId,
                            child: Text(
                              vehicle.plateNumber,
                              textDirection: TextDirection.ltr,
                              style: context.text.bodyMedium,
                            ),
                          ),
                      ],
                      onChanged: (value) => setState(() => _vehicleId = value),
                    ),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      key: const Key('booking_service'),
                      isExpanded: true,
                      value: _serviceTypeId,
                      dropdownColor: c.surface,
                      hint: Text(tr(context, 'chooseServices')),
                      items: [
                        for (final service in _serviceTypes)
                          DropdownMenuItem(
                            value: service.serviceTypeId,
                            child: Text(
                              '${service.name} · ${service.price}',
                              style: context.text.bodyMedium,
                            ),
                          ),
                      ],
                      onChanged: (value) =>
                          setState(() => _serviceTypeId = value),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _problem,
                    maxLines: 2,
                    decoration: InputDecoration(
                      hintText: tr(context, 'problemDescription'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SoftButton(
                    label: tr(context, 'confirmAppointment'),
                    icon: Icons.event_available_rounded,
                    height: 44,
                    onTap: _busy ? null : _book,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            AppCard(
              onTap: (_busy || !_active) ? null : _deactivate,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.person_off_outlined, size: 17, color: c.danger),
                  const SizedBox(width: 8),
                  Text(
                    _active
                        ? tr(context, 'deactivateAction')
                        : tr(context, 'inactiveLabel'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: c.danger,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../api/api_config.dart';
import '../app_state.dart';
import '../data/drivecare_data.dart';
import '../i18n.dart';
import '../theme/app_theme.dart';
import '../widgets/drive_map.dart';
import '../widgets/ui.dart';

class BookingScreen extends StatefulWidget {
  const BookingScreen({
    super.key,
    this.initialDescription,
    this.initialVehicleId,
  });

  /// Prefilled by the Ask AutoCare booking handoff. Never auto-submits.
  final String? initialDescription;
  final int? initialVehicleId;

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  final _search = TextEditingController();
  final _problem = TextEditingController();
  final Set<int> _services = {};
  int _selected = 0;
  bool _booking = false;
  late DateTime _date = DateTime.now().add(const Duration(days: 3));
  TimeOfDay _time = const TimeOfDay(hour: 13, minute: 0);

  @override
  void initState() {
    super.initState();
    final description = widget.initialDescription?.trim() ?? '';
    if (description.isNotEmpty) _problem.text = description;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final state = AppScope.of(context);
      if (state.isLive && state.serviceTypes.isEmpty) state.refreshAll();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _problem.dispose();
    super.dispose();
  }

  DateTime get _requestedUtc => DateTime.utc(
    _date.year,
    _date.month,
    _date.day,
    _time.hour,
    _time.minute,
  ).subtract(ApiConfig.serviceCenterUtcOffset);

  List<ServiceCenter> get _filtered {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return DriveCareData.centers;
    return DriveCareData.centers.where((center) {
      return tr(context, center.nameKey).toLowerCase().contains(query) ||
          tr(context, center.serviceKey).toLowerCase().contains(query);
    }).toList();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 120)),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null && mounted) setState(() => _time = picked);
  }

  Future<void> _confirm(ServiceCenter center) async {
    final state = AppScope.of(context);
    final name = tr(context, center.nameKey);

    if (!state.isLive) {
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          icon: Icon(Icons.event_available_rounded, color: context.colors.gold),
          title: Text(tr(context, 'confirmAppointment')),
          content: Text(
            trArgs(context, 'appointmentConfirmed', {'name': name}),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(tr(context, 'done')),
            ),
          ],
        ),
      );
      return;
    }

    final vehicleId = widget.initialVehicleId ?? state.vehicle?.vehicleId;
    if (_services.isEmpty) {
      showAppSnack(
        context,
        tr(context, 'requiredService'),
        icon: Icons.info_outline_rounded,
      );
      return;
    }
    if (vehicleId == null) {
      showAppSnack(
        context,
        tr(context, 'noData'),
        icon: Icons.info_outline_rounded,
      );
      return;
    }

    setState(() => _booking = true);
    final error = await state.bookService(
      vehicleId: vehicleId,
      when: _requestedUtc,
      description: _problem.text.trim().isEmpty
          ? tr(context, 'bookingTitle')
          : _problem.text.trim(),
      serviceTypeIds: _services.toList(),
    );
    if (!mounted) return;
    setState(() => _booking = false);
    if (error != null) {
      showAppSnack(context, error, icon: Icons.error_outline_rounded);
      return;
    }
    final number = state.upcomingAppointment?.appointmentNumber;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(Icons.event_available_rounded, color: context.colors.gold),
        title: Text(tr(context, 'confirmAppointment')),
        content: Text(
          number == null || number.isEmpty
              ? trArgs(context, 'appointmentConfirmed', {'name': name})
              : trArgs(context, 'appointmentBooked', {'n': number}),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(tr(context, 'done')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final state = AppScope.of(context);
    final centers = _filtered;
    final selectedIndex = centers.isEmpty
        ? null
        : _selected.clamp(0, centers.length - 1);

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          children: [
            PageHeader(
              title: tr(context, 'bookingTitle'),
              subtitle: tr(context, 'bookingSubtitle'),
            ),
            const SizedBox(height: 14),
            _SearchField(
              controller: _search,
              hint: tr(context, 'searchMechanic'),
              onChanged: (_) => setState(() => _selected = 0),
            ),
            const SizedBox(height: 12),
            DriveMap(
              height: 190,
              points: [for (final center in centers) center.points],
              selectedIndex: selectedIndex,
              overlay: Padding(
                padding: const EdgeInsets.all(10),
                child: Align(
                  alignment: AlignmentDirectional.topStart,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: c.surface.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: c.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.place_rounded, size: 13, color: c.gold),
                        const SizedBox(width: 5),
                        Text(
                          tr(context, 'nearYou'),
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (centers.isEmpty)
              AppCard(
                child: Center(
                  child: Text(
                    tr(context, 'noResults'),
                    textAlign: TextAlign.center,
                    style: context.text.bodyMedium,
                  ),
                ),
              ),
            for (var i = 0; i < centers.length; i++) ...[
              _CenterCard(
                center: centers[i],
                selected: selectedIndex == i,
                onTap: () => setState(() => _selected = i),
              ),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _PickerTile(
                    icon: Icons.calendar_today_rounded,
                    label: tr(context, 'date'),
                    value: MaterialLocalizations.of(context)
                        .formatMediumDate(_date),
                    onTap: _pickDate,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _PickerTile(
                    icon: Icons.schedule_rounded,
                    label: tr(context, 'time'),
                    value: _time.format(context),
                    onTap: _pickTime,
                  ),
                ),
              ],
            ),
            if (state.serviceTypes.isNotEmpty) ...[
              const SizedBox(height: 18),
              SectionHeader(title: tr(context, 'chooseServices')),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final service in state.serviceTypes)
                    _ServiceChip(
                      name: service.name,
                      price: '${state.currency} ${service.price}',
                      selected: _services.contains(service.serviceTypeId),
                      onTap: () => setState(() {
                        if (!_services.remove(service.serviceTypeId)) {
                          _services.add(service.serviceTypeId);
                        }
                      }),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            AppCard(
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 2,
              ),
              child: TextField(
                key: const Key('booking_problem'),
                controller: _problem,
                minLines: 1,
                maxLines: 3,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: tr(context, 'problemDescription'),
                  border: InputBorder.none,
                  prefixIcon: Icon(
                    Icons.build_circle_outlined,
                    size: 18,
                    color: c.gold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            GoldButton(
              label: tr(context, 'confirmAppointment'),
              icon: Icons.event_available_rounded,
              busy: _booking,
              onTap: centers.isEmpty
                  ? null
                  : () => _confirm(centers[selectedIndex!]),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServiceChip extends StatelessWidget {
  const _ServiceChip({
    required this.name,
    required this.price,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final String price;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? c.gold.withValues(alpha: 0.10) : c.surfaceAlt,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? c.gold.withValues(alpha: 0.55) : c.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              Icon(Icons.check_circle_rounded, size: 14, color: c.gold),
              const SizedBox(width: 5),
            ],
            Text(
              name,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: selected ? c.gold : c.textPrimary,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              price,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: c.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.hint,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: c.textPrimary,
      ),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search_rounded, size: 18),
        suffixIcon: Icon(Icons.tune_rounded, size: 17, color: c.gold),
        contentPadding: const EdgeInsets.symmetric(vertical: 13),
      ),
    );
  }
}

class _CenterCard extends StatelessWidget {
  const _CenterCard({
    required this.center,
    required this.selected,
    required this.onTap,
  });

  final ServiceCenter center;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      onTap: onTap,
      goldBorder: selected,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: c.gold.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.car_repair_rounded, size: 19, color: c.gold),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr(context, center.nameKey),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(Icons.star_rounded, size: 14, color: c.gold),
                    const SizedBox(width: 3),
                    Text(
                      center.rating.toStringAsFixed(1),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                    if (selected) ...[
                      const SizedBox(width: 6),
                      Icon(Icons.check_circle_rounded, size: 15, color: c.gold),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '${tr(context, center.serviceKey)} · '
                  '${trArgs(context, 'kmAway', {'n': center.distanceKm.toStringAsFixed(1)})}',
                  style: context.text.bodySmall,
                ),
                const SizedBox(height: 7),
                Row(
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 11,
                      color: c.textSecondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${tr(context, 'openUntil')} ${center.closesAt}',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w500,
                        color: c.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '\$${center.price}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: c.gold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, size: 16, color: c.gold),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: context.text.bodySmall),
                const SizedBox(height: 1),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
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

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../theme/app_theme.dart';
import '../widgets/drive_map.dart';
import '../widgets/ui.dart';

class RoadsideScreen extends StatefulWidget {
  const RoadsideScreen({super.key});

  @override
  State<RoadsideScreen> createState() => _RoadsideScreenState();
}

class _RoadsideScreenState extends State<RoadsideScreen> {
  int? _selected;

  static const _services = [
    ('towing', Icons.local_shipping_outlined),
    ('flatTire', Icons.tire_repair_rounded),
    ('batteryJump', Icons.battery_charging_full_rounded),
    ('fuelDelivery', Icons.local_gas_station_rounded),
  ];

  Future<void> _sendSos() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(Icons.sos_rounded, color: context.colors.danger, size: 30),
        title: Text(tr(context, 'confirmSos')),
        content: Text(tr(context, 'sosConfirmBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(tr(context, 'cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              tr(context, 'sendRequest'),
              style: TextStyle(
                color: context.colors.gold,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    showAppSnack(
      context,
      tr(context, 'requestSent'),
      icon: Icons.support_agent_rounded,
    );
  }

  void _selectService(int index) {
    setState(() => _selected = index);
    showAppSnack(
      context,
      trArgs(context, 'serviceRequested', {
        'service': tr(context, _services[index].$1),
      }),
      icon: _services[index].$2,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          children: [
            PageHeader(
              title: tr(context, 'roadsideTitle'),
              subtitle: tr(context, 'roadsideSubtitle'),
            ),
            const SizedBox(height: 14),
            _SearchBox(
              hint: tr(context, 'searchMechanic'),
              onTap: () => showModalBottomSheet<void>(
                context: context,
                showDragHandle: true,
                builder: (context) => Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(context, 'nearYou'),
                        style: context.text.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const IconTile(icon: Icons.car_repair_rounded),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Apex Auto Repair',
                              style: context.text.titleMedium,
                            ),
                          ),
                          StatusBadge(label: '1.4 km', tone: BadgeTone.gold),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const IconTile(icon: Icons.car_repair_rounded),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Precision Motors',
                              style: context.text.titleMedium,
                            ),
                          ),
                          StatusBadge(label: '2.3 km', tone: BadgeTone.gold),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: GoldButton(
                          label: tr(context, 'close'),
                          onTap: () => Navigator.of(context).pop(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            DriveMap(
              height: 208,
              points: const [
                Offset(0.26, 0.42),
                Offset(0.72, 0.34),
                Offset(0.55, 0.74),
              ],
              selectedIndex: 0,
              overlay: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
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
                          Icon(
                            Icons.my_location_rounded,
                            size: 13,
                            color: c.gold,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            tr(context, 'yourLocation'),
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: c.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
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
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: c.positive,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '3 ${tr(context, 'nearYou')}',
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
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            GoldButton(
              label: tr(context, 'sosCall'),
              icon: Icons.phone_in_talk_rounded,
              height: 56,
              onTap: _sendSos,
              trailing: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: c.danger,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'SOS',
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            SectionHeader(title: tr(context, 'quickServices')),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _ServiceCard(
                    label: tr(context, 'towing'),
                    icon: _services[0].$2,
                    selected: _selected == 0,
                    onTap: () => _selectService(0),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ServiceCard(
                    label: tr(context, 'flatTire'),
                    icon: _services[1].$2,
                    selected: _selected == 1,
                    onTap: () => _selectService(1),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _ServiceCard(
                    label: tr(context, 'batteryJump'),
                    icon: _services[2].$2,
                    selected: _selected == 2,
                    onTap: () => _selectService(2),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ServiceCard(
                    label: tr(context, 'fuelDelivery'),
                    icon: _services[3].$2,
                    selected: _selected == 3,
                    onTap: () => _selectService(3),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            AppCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconTile(
                        icon: Icons.support_agent_rounded,
                        color: c.positive,
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr(context, 'technicianOnWay'),
                              style: context.text.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              tr(context, 'etaDetail'),
                              style: context.text.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '12',
                            style: TextStyle(
                              fontSize: 22,
                              height: 1,
                              fontWeight: FontWeight.w800,
                              color: c.gold,
                            ),
                          ),
                          Text(
                            tr(context, 'min'),
                            style: TextStyle(
                              fontSize: 9,
                              color: c.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: 0.62,
                      minHeight: 6,
                      backgroundColor: c.surfaceAlt,
                      valueColor: AlwaysStoppedAnimation(c.gold),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      Text(
                        tr(context, 'liveEta'),
                        style: context.text.bodySmall,
                      ),
                      const Spacer(),
                      StatusBadge(
                        label: tr(context, 'arrivingIn'),
                        tone: BadgeTone.gold,
                      ),
                    ],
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

class _SearchBox extends StatelessWidget {
  const _SearchBox({required this.hint, required this.onTap});

  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.border),
          ),
          child: Row(
            children: [
              Icon(Icons.search_rounded, size: 18, color: c.textSecondary),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  hint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: c.textSecondary,
                  ),
                ),
              ),
              Icon(Icons.tune_rounded, size: 17, color: c.gold),
            ],
          ),
        ),
      ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      goldBorder: selected,
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: c.gold.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 17, color: c.gold),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              label,
              maxLines: 2,
              style: TextStyle(
                fontSize: 10.5,
                height: 1.3,
                fontWeight: FontWeight.w600,
                color: c.textPrimary,
              ),
            ),
          ),
          if (selected)
            Icon(Icons.check_circle_rounded, size: 15, color: c.gold),
        ],
      ),
    );
  }
}

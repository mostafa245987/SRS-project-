import '../styles/strings.dart';

import 'package:flutter/material.dart';

import '../storage/api_config.dart';
import '../storage/service_order_repository.dart';
import '../styles/customer_home_appearance.dart';
import '../utils/app_enums.dart';

typedef Booking = Map<String, dynamic>;

class BookedAppointmentCard extends StatelessWidget {
  const BookedAppointmentCard({
    super.key,
    required this.booking,
    required this.nowUtc,
    required this.onCheckIn,
  });
  final Booking booking;
  final DateTime nowUtc;
  final VoidCallback? onCheckIn;

  @override
  Widget build(BuildContext context) {
    final time = ServiceOrderRepository.formatPickupEstimate(
      booking['requestedDatetime'] as String?,
      nowUtc: nowUtc,
      serviceCenterOffset: ApiConfig.serviceCenterUtcOffset,
    );
    final services = (booking['requestedServices'] as List? ?? [])
        .map((s) => s['name'])
        .join(', ');
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: CustomerHomeAppearance.of(context).surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CustomerHomeAppearance.of(context).border),
        boxShadow: CustomerHomeAppearance.of(context).cardShadows,
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            booking['customerName'] as String,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            context.tr(
              "${booking['vehicleName']} • ${context.id(booking['plateNumber'] as String)}",
            ),
          ),
          const SizedBox(height: 8),
          Text(
            context.tr(
              "${context.tr(time ?? 'Time unavailable')} (${ApiConfig.serviceCenterTimeZoneLabel})",
            ),
            style: TextStyle(
              color: CustomerHomeAppearance.of(context).accent,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (services.isNotEmpty) Text(context.tr('Services: $services')),
          if (booking['problemDescription'] != null)
            Text(context.tr("Notes: ${booking['problemDescription']}")),
          const SizedBox(height: 10),
          FilledButton(
            key: Key("checkin_${booking['appointmentId']}"),
            onPressed: onCheckIn,
            child: Text(context.tr('Check In')),
          ),
        ],
      ),
    );
  }
}

typedef AdvisorConfirmation = ({String input, bool confirmed});

class AdvisorActionDialog extends StatefulWidget {
  const AdvisorActionDialog.checkIn(this.booking, {super.key}) : order = null;
  const AdvisorActionDialog.cancel(this.order, {super.key}) : booking = null;
  final Booking? booking;
  final AdvisorOrderSummary? order;
  @override
  State<AdvisorActionDialog> createState() => _AdvisorActionDialogState();
}

class _AdvisorActionDialogState extends State<AdvisorActionDialog> {
  final _form = GlobalKey<FormState>();
  bool _confirmed = false;
  late String _input;
  bool _sent = false;

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final km = widget.booking?['currentOdometerKm'] as int?;
    final consent = switch (order?.status) {
      JobStatus.inService => 'The customer approved cancellation.',
      JobStatus.waitingForParts => 'The customer refused to wait for parts.',
      _ => null,
    };
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      title: Text(context.tr(order == null ? 'Check In' : 'Cancel Order')),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.tr(
                order == null
                    ? "${widget.booking!['customerName']} • ${context.id(widget.booking!['plateNumber'] as String)}"
                    : '${context.id(order.orderNumber)} • ${context.tr(order.status.label)}\n${order.customerName} • ${context.id(order.plateNumber)}',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              context.tr(
                order == null
                    ? 'Odometer (km) • minimum $km'
                    : 'Cancellation reason',
              ),
            ),
            const SizedBox(height: 6),
            TextFormField(
              key: const Key('advisor_action_input'),
              initialValue: km?.toString(),
              keyboardType: order == null
                  ? TextInputType.number
                  : TextInputType.multiline,
              maxLines: order == null ? 1 : 3,
              decoration: InputDecoration(
                border: OutlineInputBorder(),
                errorMaxLines: 4,
              ),
              onSaved: (value) => _input = value!.trim(),
              validator: (value) {
                final text = value!.trim();
                if (order != null) {
                  if (text.isEmpty) return context.tr('Enter a reason.');
                  if (text.length > 1000) {
                    return context.tr('Use at most 1000 characters.');
                  }
                } else {
                  final reading = int.tryParse(text, radix: 10);
                  if (reading == null || reading < km!) {
                    return context.tr('Enter at least $km km.');
                  }
                }
                return null;
              },
            ),
            if (consent != null)
              CheckboxListTile(
                key: const Key('advisor_consent'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(context.tr(consent)),
                value: _confirmed,
                onChanged: (v) => setState(() => _confirmed = v == true),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('Back')),
        ),
        FilledButton(
          key: const Key('advisor_confirm'),
          onPressed: consent != null && !_confirmed
              ? null
              : () {
                  if (_sent || !_form.currentState!.validate()) return;
                  _sent = true;
                  _form.currentState!.save();
                  Navigator.pop(context, (
                    input: _input,
                    confirmed: _confirmed,
                  ));
                },
          child: Text(
            context.tr(order == null ? 'Check In' : 'Confirm cancellation'),
          ),
        ),
      ],
    );
  }
}

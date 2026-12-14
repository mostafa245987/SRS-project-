import '../styles/strings.dart';

import 'package:flutter/material.dart';

import '../storage/service_order_repository.dart';

enum IntakeAction { find, register, vehicle, edit, deactivate }

class IntakeDialog extends StatefulWidget {
  const IntakeDialog({
    super.key,
    required this.action,
    required this.repository,
    required this.token,
    this.owner,
  });
  final IntakeAction action;
  final ServiceOrderRepository repository;
  final String token;
  final AdvisorCustomerOption? owner;

  @override
  State<IntakeDialog> createState() => _IntakeDialogState();
}

class _IntakeDialogState extends State<IntakeDialog> {
  final _form = GlobalKey<FormState>();
  final _values = <String, String>{};
  bool _busy = false;
  String? _error;
  List<Map<String, dynamic>>? _matches;

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    _form.currentState!.save();
    setState(() {
      _busy = true;
      _error = null;
      _matches = null;
    });
    final repo = widget.repository;
    final token = widget.token;
    try {
      switch (widget.action) {
        case IntakeAction.deactivate:
          final data = await repo.deactivateCustomer(
            token,
            widget.owner!.customerId,
          );
          if (mounted) Navigator.pop(context, data);
        case IntakeAction.edit:
          final result = await repo.editCustomer(
            token,
            widget.owner!.customerId,
            {
              'fullName': _values['name']!,
              'phone': _values['phone']!,
              'email': _values['email']!,
              'address': _values['address']!,
            },
          );
          if (mounted) Navigator.pop(context, result);
        case IntakeAction.find:
          final rows = await repo.searchCustomers(
            token: token,
            query: _values['query']!,
          );
          if (mounted) {
            setState(
              () => _matches = rows
                  .where((row) => row['isActive'] != false)
                  .toList(),
            );
          }
        case IntakeAction.register:
          final customer = await repo.createCustomer(
            token: token,
            fullName: _values['name']!,
            phone: _values['phone']!,
            email: _values['email'],
            address: _values['address'],
          );
          if (mounted) Navigator.pop(context, customer);
        case IntakeAction.vehicle:
          final vehicle = await repo.registerVehicle(
            token: token,
            customerId: widget.owner!.customerId,
            plateNumber: _values['plate']!,
            make: _values['make']!,
            model: _values['model']!,
            modelYear: int.parse(_values['year']!),
            currentOdometerKm: int.parse(_values['km']!),
            vin: _values['vin'],
          );
          if (mounted) Navigator.pop(context, vehicle);
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not confirm the request. Check your connection and refresh before retrying.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(
    String id,
    String label, {
    TextInputType? keyboard,
    bool optional = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        key: ValueKey('intake_$id'),
        initialValue: widget.action == IntakeAction.edit
            ? switch (id) {
                'name' => widget.owner!.fullName,
                'phone' => widget.owner!.phone,
                'email' => widget.owner!.email,
                'address' => widget.owner!.address,
                _ => null,
              }
            : null,
        enabled: !_busy,
        textDirection: const ['vin', 'plate'].contains(id)
            ? TextDirection.ltr
            : null,
        keyboardType: keyboard,
        decoration: InputDecoration(
          labelText: context.tr(label),
          errorMaxLines: 5,
          border: const OutlineInputBorder(),
        ),
        onSaved: (text) => _values[id] = text!.trim(),
        onChanged: id == 'query'
            ? (_) => setState(() => _matches = null)
            : null,
        onFieldSubmitted: id == 'query' ? (_) => _submit() : null,
        validator: (text) {
          final value = text!.trim();
          if (!optional && value.isEmpty) return context.tr('Required');
          final number = int.tryParse(value, radix: 10);
          if (id == 'year' &&
              (number == null || number < 1886 || number > 2100)) {
            return context.tr('Enter a year from 1886 to 2100');
          }
          if (id == 'km' && (number == null || number < 0)) {
            return context.tr('Enter whole kilometres, zero or more');
          }
          return null;
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (title, button) = switch (widget.action) {
      IntakeAction.edit => ('Edit customer', 'Save changes'),
      IntakeAction.deactivate => ('Deactivate customer?', 'Deactivate'),
      IntakeAction.find => ('Find customer', 'Search'),
      IntakeAction.register => ('Register customer', 'Save customer'),
      IntakeAction.vehicle => ('Add vehicle', 'Save vehicle'),
    };
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text(context.tr(title)),
        scrollable: true,
        content: SizedBox(
          width: 420,
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.action == IntakeAction.deactivate)
                  Text(
                    context.tr(
                      'Deactivate ${widget.owner!.fullName}? Sign-in and new intake will stop. Workshop records will remain.',
                    ),
                  )
                else if (widget.action == IntakeAction.find) ...[
                  _field('query', 'Name, phone, email, plate or order ID'),
                  if (_matches?.isEmpty ?? false)
                    Text(context.tr('No active customers found.')),
                  for (final row in _matches ?? const <Map<String, dynamic>>[])
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(row['fullName'] as String),
                      subtitle: Text(
                        context.tr(
                          [
                            row['phone'],
                            row['email'],
                            '#${row['customerId']}',
                          ].whereType<String>().join(' • '),
                        ),
                      ),
                      onTap: () => Navigator.pop(context, row),
                    ),
                ] else if (widget.action != IntakeAction.vehicle) ...[
                  _field('name', 'Full name'),
                  _field('phone', 'Phone', keyboard: TextInputType.phone),
                  _field(
                    'email',
                    'Email (optional)',
                    optional: true,
                    keyboard: TextInputType.emailAddress,
                  ),
                  _field('address', 'Address (optional)', optional: true),
                ] else ...[
                  Text(
                    context.tr(
                      'Owner: ${widget.owner!.fullName} (#${widget.owner!.customerId})',
                    ),
                  ),
                  const SizedBox(height: 16),
                  _field('plate', 'Plate number'),
                  _field('make', 'Make'),
                  _field('model', 'Model'),
                  _field('year', 'Model year', keyboard: TextInputType.number),
                  _field(
                    'km',
                    'Current odometer (km)',
                    keyboard: TextInputType.number,
                  ),
                  _field('vin', 'VIN (optional)', optional: true),
                ],
                if (_error != null)
                  Text(
                    context.errorText(_error!),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(context.tr('Close')),
          ),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(context.tr(_busy ? 'Please wait…' : button)),
          ),
        ],
      ),
    );
  }
}

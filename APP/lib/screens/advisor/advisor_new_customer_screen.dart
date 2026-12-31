import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/drivecare_api.dart';
import '../../app_state.dart';
import '../../i18n.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui.dart';

/// FR-01 / FR-02: the advisor adds a customer and the customer's car in one
/// step. The server needs two calls: create the customer, then register the
/// vehicle under that customer.
class AdvisorNewCustomerScreen extends StatefulWidget {
  const AdvisorNewCustomerScreen({super.key});

  @override
  State<AdvisorNewCustomerScreen> createState() =>
      _AdvisorNewCustomerScreenState();
}

class _AdvisorNewCustomerScreenState extends State<AdvisorNewCustomerScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _address = TextEditingController();
  final _plate = TextEditingController();
  final _make = TextEditingController();
  final _model = TextEditingController();
  final _year = TextEditingController(
    text: DateTime.now().year.toString(),
  );
  final _odometer = TextEditingController();
  final _vin = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    _plate.dispose();
    _make.dispose();
    _model.dispose();
    _year.dispose();
    _odometer.dispose();
    _vin.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    final plate = _plate.text.trim();
    final make = _make.text.trim();
    final model = _model.text.trim();
    final year = int.tryParse(_year.text.trim());
    final odometer = int.tryParse(_odometer.text.trim());

    final valid =
        name.isNotEmpty &&
        phone.isNotEmpty &&
        plate.isNotEmpty &&
        make.isNotEmpty &&
        model.isNotEmpty &&
        year != null &&
        year >= 1886 &&
        year <= 2100 &&
        odometer != null &&
        odometer >= 0;
    if (!valid) {
      showAppSnack(
        context,
        tr(context, 'checkFields'),
        icon: Icons.info_outline_rounded,
      );
      return;
    }

    final state = AppScope.of(context);
    if (state.isDemo) {
      showAppSnack(
        context,
        tr(context, 'addCustomerNeedsServer'),
        icon: Icons.info_outline_rounded,
      );
      return;
    }

    setState(() => _busy = true);
    final customerId = await _createCustomer(state);
    if (!mounted) return;
    if (customerId == null) {
      setState(() => _busy = false);
      return;
    }
    final carError = await _registerVehicle(
      state,
      customerId: customerId,
      plate: plate,
      make: make,
      model: model,
      year: year,
      odometer: odometer,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (carError != null) {
      showAppSnack(
        context,
        trArgs(context, 'carAddFailed', {'error': carError}),
        icon: Icons.error_outline_rounded,
      );
    } else {
      showAppSnack(
        context,
        tr(context, 'customerCreated'),
        icon: Icons.check_circle_outline_rounded,
      );
    }
    Navigator.of(context).maybePop(true);
  }

  Future<int?> _createCustomer(AppState state) async {
    try {
      return await state.api.createCustomer(
        fullName: _name.text.trim(),
        phone: _phone.text.trim(),
        email: _email.text.trim(),
        address: _address.text.trim(),
      );
    } on ApiException catch (error) {
      if (mounted) {
        showAppSnack(
          context,
          error.message,
          icon: Icons.error_outline_rounded,
        );
      }
      return null;
    }
  }

  Future<String?> _registerVehicle(
    AppState state, {
    required int customerId,
    required String plate,
    required String make,
    required String model,
    required int year,
    required int odometer,
  }) async {
    try {
      await state.api.registerVehicle(
        customerId: customerId,
        plateNumber: plate,
        make: make,
        model: model,
        modelYear: year,
        currentOdometerKm: odometer,
        vin: _vin.text.trim(),
      );
      return null;
    } on ApiException catch (error) {
      return error.message;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            PageHeader(
              title: tr(context, 'newCustomerTitle'),
              subtitle: tr(context, 'newCustomerSubtitle'),
            ),
            const SizedBox(height: 16),
            SectionHeader(title: tr(context, 'customerDetails')),
            const SizedBox(height: 8),
            AppCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  TextField(
                    key: const Key('new_customer_name'),
                    controller: _name,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      hintText: tr(context, 'fullName'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('new_customer_phone'),
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      hintText: tr(context, 'phoneNumber'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('new_customer_email'),
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    textDirection: TextDirection.ltr,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      hintText: tr(context, 'email'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _address,
                    decoration: InputDecoration(
                      hintText: tr(context, 'address'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SectionHeader(title: tr(context, 'carDetails')),
            const SizedBox(height: 8),
            AppCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  TextField(
                    key: const Key('new_car_plate'),
                    controller: _plate,
                    textDirection: TextDirection.ltr,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      hintText: tr(context, 'plateNumberLabel'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('new_car_make'),
                    controller: _make,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      hintText: tr(context, 'makeLabel'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('new_car_model'),
                    controller: _model,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      hintText: tr(context, 'modelLabel'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('new_car_year'),
                    controller: _year,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    textInputAction: TextInputAction.next,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(4),
                    ],
                    decoration: InputDecoration(
                      hintText: tr(context, 'modelYearLabel'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('new_car_odometer'),
                    controller: _odometer,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    textInputAction: TextInputAction.next,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    decoration: InputDecoration(
                      hintText: tr(context, 'odometerKmLabel'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('new_car_vin'),
                    controller: _vin,
                    textDirection: TextDirection.ltr,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      hintText: tr(context, 'vinLabel'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            GoldButton(
              key: const Key('new_customer_save'),
              label: tr(context, 'addCustomerAction'),
              icon: Icons.person_add_alt_1_rounded,
              height: 48,
              busy: _busy,
              onTap: _busy ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}

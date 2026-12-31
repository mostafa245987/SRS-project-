import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/drivecare_api.dart';
import '../../app_state.dart';
import '../../i18n.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui.dart';

/// FR-16: the admin adds a new spare part to the store.
class AdminNewPartScreen extends StatefulWidget {
  const AdminNewPartScreen({super.key});

  @override
  State<AdminNewPartScreen> createState() => _AdminNewPartScreenState();
}

class _AdminNewPartScreenState extends State<AdminNewPartScreen> {
  final _partNumber = TextEditingController();
  final _name = TextEditingController();
  final _unitPrice = TextEditingController();
  final _reorderLevel = TextEditingController(text: '5');
  final _stock = TextEditingController(text: '0');
  bool _busy = false;

  @override
  void dispose() {
    _partNumber.dispose();
    _name.dispose();
    _unitPrice.dispose();
    _reorderLevel.dispose();
    _stock.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final partNumber = _partNumber.text.trim();
    final name = _name.text.trim();
    final price = _unitPrice.text.trim();
    final reorderLevel = int.tryParse(_reorderLevel.text.trim());
    final stock = int.tryParse(_stock.text.trim());

    final valid =
        partNumber.isNotEmpty &&
        name.isNotEmpty &&
        (double.tryParse(price) ?? -1) >= 0 &&
        price.isNotEmpty &&
        reorderLevel != null &&
        reorderLevel >= 0 &&
        stock != null &&
        stock >= 0;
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
        tr(context, 'demoNeedsServer'),
        icon: Icons.info_outline_rounded,
      );
      return;
    }

    setState(() => _busy = true);
    try {
      await state.api.createPart(
        partNumber: partNumber,
        name: name,
        unitPrice: price,
        reorderLevel: reorderLevel,
        quantityInStock: stock,
      );
      if (!mounted) return;
      showAppSnack(
        context,
        tr(context, 'partAdded'),
        icon: Icons.check_circle_outline_rounded,
      );
      Navigator.of(context).maybePop(true);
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
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            PageHeader(
              title: tr(context, 'newPartTitle'),
              subtitle: tr(context, 'partsSubtitle'),
            ),
            const SizedBox(height: 16),
            AppCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  TextField(
                    key: const Key('new_part_number'),
                    controller: _partNumber,
                    textDirection: TextDirection.ltr,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      hintText: tr(context, 'partNumberLabel'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('new_part_name'),
                    controller: _name,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      hintText: tr(context, 'partNameLabel'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('new_part_price'),
                    controller: _unitPrice,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textDirection: TextDirection.ltr,
                    textInputAction: TextInputAction.next,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    decoration: InputDecoration(
                      hintText: tr(context, 'unitPriceLabel'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('new_part_reorder'),
                    controller: _reorderLevel,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    textInputAction: TextInputAction.next,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      hintText: tr(context, 'reorderLevelLabel'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('new_part_stock'),
                    controller: _stock,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      hintText: tr(context, 'initialStockLabel'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            GoldButton(
              key: const Key('new_part_save'),
              label: tr(context, 'saveAction'),
              icon: Icons.save_outlined,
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

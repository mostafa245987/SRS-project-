import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/drivecare_api.dart';
import '../api/models.dart';
import '../app_state.dart';
import '../data/demo_staff.dart';
import '../i18n.dart';
import '../theme/app_theme.dart';
import '../widgets/ui.dart';
import '../widgets/workspace_header.dart';
import 'admin/admin_new_part_screen.dart';

/// Who is looking at the store. The advisor adds stock, the admin adds new
/// part types, and both read the list.
enum PartsMode { advisor, admin }

class PartsScreen extends StatefulWidget {
  const PartsScreen({super.key, required this.mode});

  final PartsMode mode;

  @override
  State<PartsScreen> createState() => _PartsScreenState();
}

class _PartsScreenState extends State<PartsScreen> {
  bool _loaded = false;
  bool _loading = true;
  String? _error;
  List<SparePart> _parts = const [];
  int? _busyPartId;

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
      final parts = state.isDemo
          ? DemoStaffData.parts
          : widget.mode == PartsMode.admin
          ? await state.api.adminParts()
          : await state.api.partsCatalog();
      if (!mounted ||
          session != state.sessionGeneration ||
          request != state.requestGeneration) {
        return;
      }
      setState(() => _parts = parts);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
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

  Future<void> _restock(SparePart part) async {
    final quantity = await _askQuantity(part);
    if (!mounted || quantity == null || quantity <= 0) return;
    final state = AppScope.of(context);
    if (state.isDemo) {
      showAppSnack(
        context,
        tr(context, 'demoNeedsServer'),
        icon: Icons.info_outline_rounded,
      );
      return;
    }
    setState(() => _busyPartId = part.partId);
    try {
      await state.api.restockPart(partId: part.partId, quantity: quantity);
      if (!mounted) return;
      showAppSnack(context, tr(context, 'partRestocked'));
      await _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busyPartId = null);
    }
  }

  Future<int?> _askQuantity(SparePart part) {
    final controller = TextEditingController();
    return showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr(context, 'restockTitle')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${part.name} · ${part.partNumber}',
              textDirection: TextDirection.ltr,
              style: context.text.bodySmall,
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('restock_quantity'),
              controller: controller,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                hintText: tr(context, 'restockQuantity'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(tr(context, 'cancel')),
          ),
          TextButton(
            key: const Key('restock_confirm'),
            onPressed: () => Navigator.of(
              dialogContext,
            ).pop(int.tryParse(controller.text.trim())),
            child: Text(tr(context, 'confirm')),
          ),
        ],
      ),
    );
  }

  Future<void> _addPart() async {
    final state = AppScope.of(context);
    if (state.isDemo) {
      showAppSnack(
        context,
        tr(context, 'demoNeedsServer'),
        icon: Icons.info_outline_rounded,
      );
      return;
    }
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const AdminNewPartScreen()),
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
          WorkspaceHeader(
            icon: Icons.inventory_2_rounded,
            title: tr(context, 'partsTitle'),
            subtitle: tr(context, 'partsSubtitle'),
            trailing: const [LiveBadge()],
          ),
          const SizedBox(height: 14),
          if (widget.mode == PartsMode.admin)
            GoldButton(
              key: const Key('add_part'),
              label: tr(context, 'addPart'),
              icon: Icons.add_rounded,
              height: 44,
              onTap: _addPart,
            ),
          if (widget.mode == PartsMode.admin) const SizedBox(height: 14),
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
          else if (_parts.isEmpty)
            AppCard(
              child: Text(
                tr(context, 'partsEmpty'),
                style: context.text.bodyMedium,
              ),
            )
          else
            for (final part in _parts) ...[
              AppCard(
                key: Key('part_${part.partId}'),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            part.name,
                            style: context.text.titleMedium,
                          ),
                        ),
                        StatusBadge(
                          label: tr(
                            context,
                            part.isLowStock ? 'lowStockBadge' : 'inStockBadge',
                          ),
                          tone: part.isLowStock
                              ? BadgeTone.gold
                              : BadgeTone.positive,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${part.partNumber} · ${part.quantityInStock} ${tr(context, 'unitsLabel')}'
                      '${part.unitPrice == null ? '' : ' · ${part.unitPrice} ${tr(context, 'currencyShort')}'}',
                      textDirection: TextDirection.ltr,
                      style: context.text.bodySmall,
                    ),
                    if (widget.mode == PartsMode.advisor) ...[
                      const SizedBox(height: 8),
                      SoftButton(
                        key: Key('restock_${part.partId}'),
                        label: tr(context, 'restockAction'),
                        icon: Icons.add_box_outlined,
                        height: 38,
                        onTap: _busyPartId == null ? () => _restock(part) : null,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
          if (widget.mode == PartsMode.advisor)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                tr(context, 'advisorPartsHint'),
                style: TextStyle(fontSize: 10.5, color: c.textSecondary),
              ),
            ),
        ],
      ),
    );
  }
}

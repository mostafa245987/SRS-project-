import '../styles/strings.dart';

import 'package:flutter/material.dart';

import '../storage/admin_section.dart';
import '../storage/service_order_repository.dart';
import '../styles/app_theme.dart';
import '../styles/customer_home_appearance.dart';
import '../utils/app_enums.dart';

const _figures = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);
typedef _Row = Map<String, dynamic>;

String? _price(String value) {
  if (!RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(value)) return null;
  final pieces = value.split('.');
  final whole = BigInt.parse(pieces.first, radix: 10);
  if (whole > BigInt.parse('9999999999')) return null;
  final fraction = pieces.length == 1 ? '00' : pieces.last.padRight(2, '0');
  return '$whole.$fraction';
}

class AdminDirectory extends StatefulWidget {
  const AdminDirectory({
    super.key,
    required this.section,
    required this.repository,
    required this.token,
    required this.userId,
    required this.isCurrent,
    required this.onClose,
  });
  final AdminSection section;
  final ServiceOrderRepository repository;
  final String token;
  final int userId;
  final bool Function() isCurrent;
  final VoidCallback onClose;
  @override
  State<AdminDirectory> createState() => _AdminDirectoryState();
}

class _AdminDirectoryState extends State<AdminDirectory> {
  List<_Row> _rows = const [];
  _Row? _editing;
  bool _loading = false;
  String? _error, _message;
  AdminSection get section => widget.section;
  bool get current => mounted && widget.isCurrent();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!current || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await widget.repository.fetchAdminRecords(
        token: widget.token,
        section: section,
      );
      if (current) setState(() => _rows = rows);
    } catch (e) {
      if (current) {
        setState(
          () => _error = e is ApiException
              ? e.message
              : 'Could not load records. Check your connection.',
        );
      }
    } finally {
      if (current) setState(() => _loading = false);
    }
  }

  void _edit(_Row row) {
    if (current) {
      setState(() {
        _editing = row;
        _message = null;
      });
    }
  }

  Widget _record(_Row row) {
    final active = row['isActive'] == true;
    final employee = section == AdminSection.employees;
    final title = employee ? row['fullName'] : row['name'];
    final details = switch (section) {
      AdminSection.employees => [
        UserRole.values
                .where((r) => r.dbValue == row['role'])
                .firstOrNull
                ?.label ??
            row['role'],
        row['username'],
        row['email'],
        row['phone'],
        row['specialty'],
      ],
      AdminSection.services => [
        row['description'],
        if (row['intervalKm'] != null) 'Every ${row['intervalKm']} km',
        if (row['intervalDays'] != null) 'Every ${row['intervalDays']} days',
      ],
      AdminSection.parts => [row['partNumber']],
    };
    final price = row['unitPrice'] ?? row['standardPrice'];
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: CustomerHomeAppearance.of(context).panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            runSpacing: 4,
            children: [
              if (employee)
                Row(
                  children: [
                    ExcludeSemantics(
                      child: CircleAvatar(
                        radius: 19,
                        backgroundColor: CustomerHomeAppearance.of(context)
                            .inServiceBg,
                        foregroundColor: CustomerHomeAppearance.of(context)
                            .accent,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            context.tr(
                              (title as String)
                                  .trim()
                                  .split(RegExp(r'\s+'))
                                  .where((w) => w.isNotEmpty)
                                  .take(2)
                                  .map((w) => w.characters.first)
                                  .join()
                                  .toUpperCase(),
                            ),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                )
              else
                Text(title, style: Theme.of(context).textTheme.titleMedium),
              if (price != null)
                Text(
                  context.tr('EGP $price'),
                  style: _figures.copyWith(
                    color: CustomerHomeAppearance.of(context).accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (final detail in details.whereType<String>())
            if (detail.isNotEmpty)
              Text(
                context.tr(detail),
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(fontFeatures: AppTheme.figures),
              ),
          if (section == AdminSection.parts) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 24,
              runSpacing: 4,
              children: [
                Text(
                  context.tr("On hand  ${row['quantityInStock']}"),
                  style: _figures,
                ),
                Text(
                  context.tr("Reorder at  ${row['reorderLevel']}"),
                  style: _figures,
                ),
              ],
            ),
          ],
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: !active
                      ? CustomerHomeAppearance.of(context).inset
                      : row['isLowStock'] == true
                      ? CustomerHomeAppearance.of(context).amberBg
                      : CustomerHomeAppearance.of(context).emeraldBg,
                  borderRadius: BorderRadius.circular(18),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                child: Text(
                  context.tr(
                    !active
                        ? 'Inactive'
                        : row['isLowStock'] == true
                        ? 'Low stock'
                        : 'Active',
                  ),
                  style: TextStyle(
                    color: !active
                        ? CustomerHomeAppearance.of(context).muted
                        : row['isLowStock'] == true
                        ? CustomerHomeAppearance.of(context).amberFg
                        : CustomerHomeAppearance.of(context).emeraldFg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(
                key: Key("edit_${section.path}_${row[section.idField]}"),
                onPressed: () => _edit(row),
                child: Text(context.tr('Edit')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_editing != null) {
      return _RecordForm(
        directory: widget,
        row: _editing!,
        onClose: (message) {
          if (!current) return;
          setState(() {
            _editing = null;
            _message = message;
          });
          if (message != null) _load();
        },
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) widget.onClose();
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: MediaQuery.textScalerOf(context).scale(16) > 21
              ? 88
              : 56,
          leading: BackButton(onPressed: widget.onClose),
          title: Text(
            context.tr(section.title),
            maxLines: 2,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          actions: [
            IconButton(
              tooltip: context.tr('Refresh'),
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_message != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    context.tr(_message!),
                    style: TextStyle(
                      color: CustomerHomeAppearance.of(context).emeraldFg,
                    ),
                  ),
                ),
              if (_loading)
                Text(context.tr('Loading records…'))
              else if (_error != null) ...[
                Text(context.errorText(_error!)),
                OutlinedButton(
                  onPressed: _load,
                  child: Text(context.tr('Retry')),
                ),
              ] else ...[
                FilledButton(
                  key: const Key('admin_add'),
                  onPressed: () => _edit({}),
                  child: Text(context.tr('Add ${section.singular}')),
                ),
                if (_rows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: Text(
                      context.tr('No records yet. Use Add to create one.'),
                    ),
                  ),
                const SizedBox(height: 16),
                for (final row in _rows) _record(row),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RecordForm extends StatefulWidget {
  const _RecordForm({
    required this.directory,
    required this.row,
    required this.onClose,
  });
  final AdminDirectory directory;
  final _Row row;
  final ValueChanged<String?> onClose;
  @override
  State<_RecordForm> createState() => _RecordFormState();
}

class _RecordFormState extends State<_RecordForm> {
  final _key = GlobalKey<FormState>();
  final _fields = <String, dynamic>{};
  late bool _active = widget.row['isActive'] ?? true;
  late String? _role = widget.row['role'];
  bool _saving = false;
  String? _error;
  AdminDirectory get directory => widget.directory;
  AdminSection get section => directory.section;
  bool get creating => widget.row.isEmpty;
  bool get self =>
      section == AdminSection.employees &&
      widget.row['userId'] == directory.userId;
  bool get current => mounted && directory.isCurrent();

  Future<void> _save() async {
    if (!current || _saving || !_key.currentState!.validate()) return;
    _key.currentState!.save();
    if (section == AdminSection.employees && !self) {
      _fields['role'] = _role;
    }
    if (!creating && !self) _fields['isActive'] = _active;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await directory.repository.saveAdminRecord(
        token: directory.token,
        section: section,
        id: widget.row[section.idField],
        fields: _fields,
      );
      if (current) {
        widget.onClose(
          _active ? 'Changes saved.' : 'Record deactivated. History retained.',
        );
      }
    } catch (e) {
      if (current) {
        setState(() {
          _saving = false;
          _error = e is ApiException
              ? e.message
              : 'Unable to confirm the save. Refresh the list before retrying.';
        });
      }
    } finally {
      _fields.clear();
    }
  }

  Widget _field(
    String name,
    String label, {
    int? limit,
    bool optional = false,
    bool price = false,
    bool number = false,
  }) {
    final secret = name == 'password';
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.tr(label),
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: CustomerHomeAppearance.of(context).accent,
            ),
          ),
          const SizedBox(height: 6),
          TextFormField(
            key: Key('admin_$name'),
            initialValue: secret ? null : widget.row[name]?.toString(),
            enabled: !_saving,
            obscureText: secret,
            enableSuggestions: !secret,
            autocorrect: !secret,
            keyboardType: price
                ? const TextInputType.numberWithOptions(decimal: true)
                : number
                ? TextInputType.number
                : null,
            style: price || number ? _figures : null,
            decoration: InputDecoration(
              border: OutlineInputBorder(),
              errorMaxLines: 5,
            ),
            validator: (raw) {
              final value = secret ? raw! : raw!.trim();
              if (value.trim().isEmpty) {
                return optional ? null : context.tr('Required');
              }
              if (limit != null && value.length > limit) {
                return context.tr('Use at most $limit characters.');
              }
              if (secret && value.length < 8) {
                return context.tr('Use at least 8 characters.');
              }
              if (name == 'username' &&
                  (value.length < 3 || RegExp(r'\s').hasMatch(value))) {
                return context.tr('Use at least 3 characters without spaces.');
              }
              if (price && _price(value) == null) {
                return context.tr(
                  'Use 0 to 9999999999.99 with up to two decimal places.',
                );
              }
              if (number) {
                final n = int.tryParse(value, radix: 10);
                final min = optional ? 1 : 0;
                if (n == null || n < min || n > 4294967295) {
                  return context.tr(
                    'Enter a whole number from $min to 4294967295.',
                  );
                }
              }
              return null;
            },
            onSaved: (raw) {
              final value = secret ? raw! : raw!.trim();
              _fields[name] = value.isEmpty
                  ? null
                  : price
                  ? _price(value)
                  : number
                  ? int.parse(value, radix: 10)
                  : value;
            },
          ),
        ],
      ),
    );
  }

  void _back() {
    if (!_saving) widget.onClose(null);
  }

  @override
  Widget build(BuildContext context) {
    final title = '${creating ? "Add" : "Edit"} ${section.singular}';
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: MediaQuery.textScalerOf(context).scale(16) > 21
              ? 88
              : 56,
          leading: BackButton(onPressed: _back),
          title: Text(
            context.tr(title),
            maxLines: 2,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _key,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (section == AdminSection.employees) ...[
                    if (!creating)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Text(
                          context.tr(
                            "${widget.row['username']}\n${widget.row['email']}",
                          ),
                        ),
                      ),
                    _field('fullName', 'Full name', limit: 100),
                    if (creating) ...[
                      _field('username', 'Username', limit: 50),
                      _field('email', 'Email', limit: 150),
                      _field(
                        'password',
                        'Unique password (8–128 characters)',
                        limit: 128,
                      ),
                      _field(
                        'phone',
                        'Phone (optional)',
                        limit: 20,
                        optional: true,
                      ),
                      _field(
                        'specialty',
                        'Specialty (optional)',
                        limit: 100,
                        optional: true,
                      ),
                    ],
                    if (self)
                      Text(
                        context.tr(
                          'Your administrator role and access cannot be changed here.',
                        ),
                      )
                    else
                      DropdownButtonFormField<String>(
                        key: const Key('admin_role'),
                        isExpanded: true,
                        initialValue: _role,
                        decoration: InputDecoration(
                          labelText: context.tr('Role'),
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          for (final role in [
                            UserRole.technician,
                            UserRole.serviceAdvisor,
                            UserRole.admin,
                          ])
                            DropdownMenuItem(
                              value: role.dbValue,
                              child: Text(
                                context.tr(role.label),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: _saving ? null : (role) => _role = role,
                        validator: (v) =>
                            v == null ? context.tr('Select a role.') : null,
                      ),
                  ] else ...[
                    _field('name', 'Name', limit: 100),
                    if (section == AdminSection.services) ...[
                      _field(
                        'standardPrice',
                        'Standard price (EGP)',
                        price: true,
                      ),
                      _field(
                        'description',
                        'Description (optional)',
                        optional: true,
                      ),
                      _field(
                        'intervalKm',
                        'Interval in km (optional)',
                        number: true,
                        optional: true,
                      ),
                      _field(
                        'intervalDays',
                        'Interval in days (optional)',
                        number: true,
                        optional: true,
                      ),
                    ] else ...[
                      _field('partNumber', 'Part code', limit: 50),
                      _field('unitPrice', 'Unit price (EGP)', price: true),
                      _field('reorderLevel', 'Reorder level', number: true),
                      Text(
                        context.tr(
                          "On hand: ${widget.row['quantityInStock'] ?? 0}. Use restock to add stock.",
                        ),
                        style: _figures,
                      ),
                    ],
                  ],
                  if (!creating && !self)
                    SwitchListTile(
                      key: const Key('admin_active'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.tr('Active')),
                      subtitle: Text(
                        context.tr(
                          _active
                              ? 'Turn off to deactivate on save.'
                              : 'History will be retained.',
                        ),
                      ),
                      value: _active,
                      onChanged: _saving
                          ? null
                          : (v) => setState(() => _active = v),
                    ),
                  if (_error != null)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        context.errorText(_error!),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  FilledButton(
                    key: const Key('admin_save'),
                    onPressed: _saving ? null : _save,
                    child: Text(
                      context.tr(
                        _saving
                            ? 'Saving…'
                            : !_active && widget.row['isActive'] == true
                            ? 'Deactivate ${section.singular}'
                            : 'Save changes',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

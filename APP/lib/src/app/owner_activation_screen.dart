import '../styles/customer_home_appearance.dart';
import '../styles/strings.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../storage/service_order_repository.dart';

class OwnerActivationScreen extends StatefulWidget {
  final bool recovery;
  const OwnerActivationScreen({
    this.recovery = false,
    super.key,
    required this.repository,
    required this.isCurrent,
  });

  final ServiceOrderRepository repository;
  final bool Function() isCurrent;

  @override
  State<OwnerActivationScreen> createState() => _OwnerActivationScreenState();
}

class _OwnerActivationScreenState extends State<OwnerActivationScreen> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _username.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _activate() async {
    if (_busy || !widget.isCurrent() || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final username = _username.text.trim();
    try {
      if (widget.recovery) {
        await widget.repository.recoverOwner(
          _code.text.trim(),
          username,
          _password.text,
        );
      } else {
        await widget.repository.activateCustomerAccount(
          activationToken: _code.text.trim(),
          username: username,
          password: _password.text,
        );
      }
      if (!mounted || !widget.isCurrent()) return;
      _code.clear();
      _password.clear();
      _confirm.clear();
      Navigator.of(context).pop(username);
    } on ApiException catch (e) {
      if (!mounted || !widget.isCurrent()) return;
      setState(
        () => _error = widget.recovery
            ? 'Check your username and recovery code or request a new code.'
            : switch (e.code) {
                'INVALID_ACTIVATION_TOKEN' => 'This code is invalid, expired, or already used. Ask your advisor for a new one.',
                'USERNAME_TAKEN' => 'This username is taken. Choose another.',
                _ => 'Unable to activate this account. Check your code or contact your advisor.',
              },
      );
    } catch (_) {
      if (!mounted || !widget.isCurrent()) return;
      setState(
        () => _error =
            'Could not confirm the request. Try signing in before retrying.',
      );
    } finally {
      if (mounted && widget.isCurrent()) setState(() => _busy = false);
    }
  }

  Widget _field(
    String id,
    String label,
    TextEditingController controller,
    String? Function(String) validate, {
    bool secret = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        key: ValueKey('activation_$id'),
        controller: controller,
        enabled: !_busy,
        obscureText: secret,
        autocorrect: false,
        enableSuggestions: false,
        textInputAction: id == 'confirm'
            ? TextInputAction.done
            : TextInputAction.next,
        onFieldSubmitted: id == 'confirm' ? (_) => _activate() : null,
        validator: (value) {
          final problem = validate(value ?? '');
          return problem == null ? null : context.tr(problem);
        },
        decoration: InputDecoration(
          prefixIcon: Icon(
            id == 'code'
                ? Icons.key_outlined
                : id == 'username'
                ? Icons.person_outline
                : Icons.lock_outline,
          ),
          labelText: context.tr(label),
          floatingLabelBehavior: MediaQuery.textScalerOf(context).scale(16) > 20
              ? FloatingLabelBehavior.always
              : FloatingLabelBehavior.auto,
          errorMaxLines: 5,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: MediaQuery.textScalerOf(context).scale(14) > 18
            ? 94
            : 56,
        title: Text(
          context.tr(widget.recovery ? 'Reset password' : 'Activate account'),
          maxLines: 2,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Container(
                decoration: CustomerHomeAppearance.of(context).panel,
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Icon(
                          widget.recovery
                              ? Icons.lock_reset_rounded
                              : Icons.verified_user_outlined,
                          color: CustomerHomeAppearance.of(context).accent,
                          size: 32,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        context.tr(
                          widget.recovery
                              ? 'Ask your advisor in person for a recovery code. Enter your existing username and choose a new password.'
                              : 'Enter the one-time code from your service advisor. Then choose a username and password.',
                        ),
                      ),
                      const SizedBox(height: 20),
                      _field(
                        'code',
                        widget.recovery ? 'Recovery code' : 'Activation code',
                        _code,
                        (v) => v.trim().length < 16
                            ? 'Enter the full code.'
                            : null,
                        secret: true,
                      ),
                      _field(
                        'username',
                        widget.recovery ? 'Username' : 'Choose username',
                        _username,
                        (v) {
                          final name = v.trim();
                          return name.length < 3 ||
                                  name.length > 50 ||
                                  name.contains(RegExp(r'\s'))
                              ? 'Use 3–50 characters with no spaces.'
                              : null;
                        },
                      ),
                      _field(
                        'password',
                        'Choose password',
                        _password,
                        (v) => v.length < 8 || v.length > 128
                            ? 'Use 8–128 characters.'
                            : null,
                        secret: true,
                      ),
                      _field(
                        'confirm',
                        'Confirm password',
                        _confirm,
                        (v) => v.isEmpty || v != _password.text
                            ? 'Passwords must match.'
                            : null,
                        secret: true,
                      ),
                      if (_error case final message?)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              context.tr(message),
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                        ),
                      FilledButton(
                        key: const Key('activation_submit'),
                        onPressed: _busy ? null : _activate,
                        child: Text(
                          context.tr(
                            widget.recovery
                                ? (_busy ? 'Resetting…' : 'Reset password')
                                : _busy
                                ? 'Activating…'
                                : 'Activate account',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AdvisorActivationDialog extends StatefulWidget {
  final bool recovery;
  const AdvisorActivationDialog({
    this.recovery = false,
    super.key,
    required this.repository,
    required this.sessionToken,
    required this.customer,
    required this.isCurrent,
  });

  final ServiceOrderRepository repository;
  final String sessionToken;
  final AdvisorCustomerOption customer;
  final bool Function() isCurrent;

  @override
  State<AdvisorActivationDialog> createState() =>
      _AdvisorActivationDialogState();
}

class _AdvisorActivationDialogState extends State<AdvisorActivationDialog> {
  bool _busy = false;
  bool _copied = false;
  String? _code;
  DateTime? _expires;
  String? _error;

  Future<void> _generate() async {
    if (_busy || _code != null || !widget.isCurrent()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = widget.recovery
          ? await widget.repository.issueRecovery(
              widget.sessionToken,
              widget.customer.customerId,
            )
          : await widget.repository.issueCustomerActivationToken(
              token: widget.sessionToken,
              customerId: widget.customer.customerId,
            );
      if (!mounted || !widget.isCurrent()) return;
      final code = result[widget.recovery ? 'recoveryCode' : 'activationToken'];
      final expiry = DateTime.tryParse(result['expiresAt'] as String? ?? '');
      if (code is! String || code.isEmpty || expiry == null) {
        throw const FormatException();
      }
      setState(() {
        _code = code;
        _expires = expiry.toLocal();
      });
    } on ApiException catch (e) {
      if (!mounted || !widget.isCurrent()) return;
      setState(
        () => _error = e.statusCode == 409
            ? 'This customer is inactive or already has a login.'
            : 'Unable to issue a code. Refresh the customer and try again.',
      );
    } catch (_) {
      if (!mounted || !widget.isCurrent()) return;
      setState(() => _error = 'Could not confirm issuance. Please try again.');
    } finally {
      if (mounted && widget.isCurrent()) setState(() => _busy = false);
    }
  }

  Future<void> _copy() async {
    final code = _code;
    if (code == null || !widget.isCurrent()) return;
    try {
      await Clipboard.setData(ClipboardData(text: code));
      if (mounted && widget.isCurrent()) setState(() => _copied = true);
    } catch (_) {
      if (mounted && widget.isCurrent()) {
        setState(() => _error = 'Could not copy the code.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final expiry = _expires;
    final code = widget.isCurrent() ? _code : null;
    return AlertDialog(
      scrollable: true,
      title: Text(
        context.tr(
          widget.recovery ? 'Owner recovery code' : 'Owner activation code',
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr(widget.customer.fullName)),
          const SizedBox(height: 12),
          if (code == null)
            Text(
              context.tr(
                'Verify identity in person first. Hand the code directly to the owner. A new code replaces any unused code.',
              ),
            ),
          if (code != null && expiry != null) ...[
            Text(
              context.tr(
                'Expires ${localizations.formatMediumDate(expiry)} at ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(expiry))}.',
              ),
            ),
            Text(
              context.tr(
                'This code won’t be shown again after you close this dialog.',
              ),
            ),
            const SizedBox(height: 12),
            SelectableText(code, textDirection: TextDirection.ltr),
          ],
          if (_error case final message?) ...[
            const SizedBox(height: 12),
            Semantics(liveRegion: true, child: Text(context.tr(message))),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('Close')),
        ),
        if (code == null)
          FilledButton(
            key: const Key('advisor_generate_activation_code'),
            onPressed: _busy || !widget.isCurrent() ? null : _generate,
            child: Text(context.tr(_busy ? 'Generating…' : 'Generate code')),
          )
        else
          FilledButton(
            key: const Key('advisor_copy_activation_code'),
            onPressed: _copy,
            child: Text(context.tr(_copied ? 'Copied' : 'Copy code')),
          ),
      ],
    );
  }
}

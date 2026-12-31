import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../i18n.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_layout.dart';
import '../widgets/brand_logo.dart';
import '../widgets/ui.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  bool _obscure = true;
  bool _terms = false;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _createAccount() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (!_terms) {
      showAppSnack(
        context,
        tr(context, 'acceptTerms'),
        icon: Icons.info_outline_rounded,
      );
      return;
    }
    final state = AppScope.of(context);
    if (_code.text.trim().isEmpty) {
      showAppSnack(
        context,
        tr(context, 'activationHint'),
        icon: Icons.info_outline_rounded,
      );
      return;
    }
    setState(() => _busy = true);
    final error = await state.activateAccount(
      code: _code.text,
      username: _email.text.trim(),
      password: _password.text,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) {
      showAppSnack(context, error, icon: Icons.error_outline_rounded);
      return;
    }
    showAppSnack(
      context,
      tr(context, 'accountActivated'),
      icon: Icons.check_circle_outline_rounded,
    );
    Navigator.of(context).pushNamed('/login');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AuthPage(
      showBack: true,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Center(child: BrandLockup(emblemSize: 52, showArabic: false)),
            const SizedBox(height: 22),
            Text(
              tr(context, 'createAccountTitle'),
              style: context.text.headlineSmall,
            ),
            const SizedBox(height: 4),
            Text(
              tr(context, 'createAccountSubtitle'),
              style: context.text.bodyMedium,
            ),
            const SizedBox(height: 22),
            AppTextField(
              controller: _name,
              hint: tr(context, 'fullName'),
              icon: Icons.person_outline_rounded,
              textInputAction: TextInputAction.next,
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? tr(context, 'checkFields')
                  : null,
            ),
            const SizedBox(height: 13),
            AppTextField(
              controller: _email,
              hint: tr(context, 'email'),
              icon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              validator: (value) {
                final text = value?.trim() ?? '';
                if (text.isEmpty || !text.contains('@')) {
                  return tr(context, 'checkFields');
                }
                return null;
              },
            ),
            const SizedBox(height: 13),
            AppTextField(
              controller: _phone,
              hint: tr(context, 'phoneNumber'),
              icon: Icons.phone_outlined,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s-]')),
              ],
              validator: (value) {
                final digits = (value ?? '').replaceAll(RegExp(r'[^0-9]'), '');
                return digits.length < 7 ? tr(context, 'checkFields') : null;
              },
            ),
            const SizedBox(height: 13),
            AppTextField(
              controller: _password,
              hint: tr(context, 'password'),
              icon: Icons.lock_outline_rounded,
              obscure: _obscure,
              textInputAction: TextInputAction.done,
              validator: (value) => (value == null || value.length < 6)
                  ? tr(context, 'passwordShort')
                  : null,
              suffixIcon: IconButton(
                tooltip: _obscure ? 'Show password' : 'Hide password',
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(
                  _obscure
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 19,
                ),
              ),
            ),
            const SizedBox(height: 13),
            AppTextField(
              controller: _code,
              hint: tr(context, 'activationCode'),
              icon: Icons.verified_user_outlined,
              textInputAction: TextInputAction.next,
              validator: (value) => (value == null || value.trim().length < 16)
                  ? tr(context, 'activationHint')
                  : null,
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: AppCheckbox(
                    value: _terms,
                    onChanged: (value) => setState(() => _terms = value),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _terms = !_terms),
                    child: Text(
                      tr(context, 'termsAgree'),
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.5,
                        fontWeight: FontWeight.w500,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            GoldButton(
              label: tr(context, 'createAccount'),
              onTap: _createAccount,
              busy: _busy,
              height: 52,
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  tr(context, 'haveAccount'),
                  style: context.text.bodyMedium,
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 30),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    tr(context, 'signIn'),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: c.gold,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

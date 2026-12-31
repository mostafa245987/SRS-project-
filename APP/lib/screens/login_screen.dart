import 'package:flutter/material.dart';

import '../api/models.dart';
import '../app_state.dart';
import '../i18n.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_layout.dart';
import '../widgets/brand_logo.dart';
import '../widgets/ui.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _account = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _remember = true;
  bool _busy = false;
  String? _errorText;

  @override
  void dispose() {
    _account.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final state = AppScope.of(context);
    state.setRememberMe(_remember);
    setState(() {
      _busy = true;
      _errorText = null;
    });
    final error = await state.signInWithCredentials(
      username: _account.text,
      password: _password.text,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) {
      // Fail closed: stay on this screen and let the user retry.
      setState(() => _errorText = error);
      return;
    }
    Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false);
  }

  Future<void> _enterDemo() async {
    final role = await showModalBottomSheet<UserRole>(
      context: context,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(context, 'demoRolesTitle'),
                style: context.text.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                tr(context, 'demoNoNetwork'),
                style: context.text.bodySmall,
              ),
              const SizedBox(height: 12),
              for (final role in const [
                UserRole.customer,
                UserRole.technician,
                UserRole.serviceAdvisor,
                UserRole.admin,
              ])
                _DemoRoleTile(
                  role: role,
                  onTap: () => Navigator.of(context).pop(role),
                ),
            ],
          ),
        ),
      ),
    );
    if (role == null || !mounted) return;
    AppScope.of(context).enterDemoMode(role: role);
    Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false);
  }

  Future<void> _resetPassword() async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(Icons.lock_reset_rounded, color: context.colors.gold),
        title: Text(tr(context, 'forgotPassword')),
        content: Text(tr(context, 'resetSent')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(tr(context, 'ok')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AuthPage(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(height: 12),
            const BrandLockup(emblemSize: 64),
            const SizedBox(height: 22),
            Text(tr(context, 'loginTitle'), style: context.text.headlineSmall),
            const SizedBox(height: 4),
            Text(
              tr(context, 'loginSubtitle'),
              textAlign: TextAlign.center,
              style: context.text.bodyMedium,
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 16),
              AppCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.cloud_off_rounded,
                      size: 18,
                      color: c.warning,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        _errorText!,
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.45,
                          fontWeight: FontWeight.w500,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _busy ? null : _signIn,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: const Size(0, 28),
                      ),
                      child: Text(
                        tr(context, 'retry'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: c.gold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 22),
            AppTextField(
              controller: _account,
              hint: tr(context, 'emailOrPhone'),
              icon: Icons.person_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? tr(context, 'checkFields')
                  : null,
            ),
            const SizedBox(height: 14),
            AppTextField(
              controller: _password,
              hint: tr(context, 'password'),
              icon: Icons.lock_outline_rounded,
              obscure: _obscure,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _signIn(),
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
            const SizedBox(height: 12),
            Row(
              children: [
                AppCheckbox(
                  value: _remember,
                  onChanged: (value) => setState(() => _remember = value),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _remember = !_remember),
                    child: Text(
                      tr(context, 'rememberMe'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _resetPassword,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    minimumSize: const Size(0, 30),
                  ),
                  child: Text(
                    tr(context, 'forgotPassword'),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: c.gold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            GoldButton(
              label: tr(context, 'signIn'),
              onTap: _signIn,
              busy: _busy,
              height: 52,
            ),
            const SizedBox(height: 10),
            SoftButton(
              label: tr(context, 'continueDemo'),
              icon: Icons.cloud_off_rounded,
              height: 46,
              onTap: _busy ? null : _enterDemo,
            ),
            const SizedBox(height: 14),
            OrDivider(label: tr(context, 'orSignInWith')),
            const SizedBox(height: 14),
            Row(
              children: [
                SocialButton(
                  label: 'Google',
                  onTap: () => showAppSnack(
                    context,
                    tr(context, 'socialUnavailable'),
                    icon: Icons.info_outline_rounded,
                  ),
                  leading: const _GoogleMark(),
                ),
                const SizedBox(width: 10),
                SocialButton(
                  label: 'Apple',
                  onTap: () => showAppSnack(
                    context,
                    tr(context, 'socialUnavailable'),
                    icon: Icons.info_outline_rounded,
                  ),
                  leading: Icon(
                    Icons.apple_rounded,
                    size: 20,
                    color: c.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () => Navigator.of(context).pushNamed('/biometric'),
              icon: Icon(Icons.fingerprint_rounded, size: 19, color: c.gold),
              label: Text(
                tr(context, 'biometricLink'),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: c.gold,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(tr(context, 'noAccount'), style: context.text.bodyMedium),
                TextButton(
                  onPressed: () => Navigator.of(context).pushNamed('/signup'),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 30),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    tr(context, 'signUp'),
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

class _DemoRoleTile extends StatelessWidget {
  const _DemoRoleTile({required this.role, required this.onTap});

  final UserRole role;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final icon = switch (role) {
      UserRole.customer => Icons.directions_car_filled_rounded,
      UserRole.technician => Icons.engineering_rounded,
      UserRole.serviceAdvisor => Icons.storefront_rounded,
      UserRole.admin => Icons.space_dashboard_rounded,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        key: Key('demo_role_${role.dbValue.toLowerCase()}'),
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            IconTile(icon: icon, size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Text(role.label, style: context.text.titleMedium),
            ),
            Icon(Icons.chevron_right_rounded, color: c.textSecondary),
          ],
        ),
      ),
    );
  }
}

class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 19,
      height: 19,
      child: CustomPaint(painter: _GooglePainter()),
    );
  }
}

class _GooglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final stroke = size.width * 0.23;
    final rect = Rect.fromCircle(
      center: center,
      radius: size.width / 2 - stroke / 2,
    );
    final colors = [
      const Color(0xFF4285F4),
      const Color(0xFF34A853),
      const Color(0xFFFBBC05),
      const Color(0xFFEA4335),
    ];
    for (var i = 0; i < 4; i++) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.butt
        ..color = colors[i];
      canvas.drawArc(rect, -0.35 + i * 1.57, 1.2, false, paint);
    }
    final bar = Paint()
      ..color = const Color(0xFF4285F4)
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;
    canvas.drawLine(
      Offset(size.width * 0.52, center.dy),
      Offset(size.width, center.dy),
      bar,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

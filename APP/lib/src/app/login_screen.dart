import '../styles/strings.dart';

import 'package:flutter/material.dart';

import '../storage/auth_repository.dart';
import '../styles/appearance_scope.dart';
import '../styles/customer_home_appearance.dart';
import '../storage/service_order_repository.dart';
import 'owner_activation_screen.dart';

/// Minimal Phase 1 sign-in screen backed by the local MySQL API,
/// with an explicit, isolated entry point into offline Demo Mode.
class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.authRepository,
    this.activationRepository,
    required this.onSignedIn,
    required this.onOpenDemoMode,
  });

  final AuthRepository authRepository;
  final ServiceOrderRepository? activationRepository;
  final ValueChanged<AuthSession> onSignedIn;
  final VoidCallback onOpenDemoMode;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _submitting = false;
  String? _errorMessage;
  bool _activationOpen = false;
  bool _activated = false;

  bool _reset = false;
  Future<void> _openActivation({bool recovery = false}) async {
    final repository = widget.activationRepository;
    if (repository == null || _activationOpen || _submitting) return;
    final auth = widget.authRepository;
    final generation = auth.sessionGeneration;
    bool current() =>
        mounted &&
        identical(widget.authRepository, auth) &&
        auth.sessionGeneration == generation &&
        auth.currentSession == null;
    if (!current()) return;
    _activationOpen = true;
    try {
      final username = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => OwnerActivationScreen(
            recovery: recovery,
            repository: repository,
            isCurrent: current,
          ),
        ),
      );
      if (!current() || username == null) return;
      _usernameController.text = username;
      _passwordController.clear();
      setState(() {
        _activated = true;
        _reset = recovery;
        _errorMessage = null;
      });
    } finally {
      _activationOpen = false;
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() {
        _errorMessage = 'Enter both username and password.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    try {
      final session = await widget.authRepository.login(
        username: username,
        password: password,
      );
      if (!mounted) return;
      widget.onSignedIn(session);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Sign in failed. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final compact =
        MediaQuery.sizeOf(context).height < 650 ||
        MediaQuery.textScalerOf(context).scale(16) > 21;
    final mark = compact ? 44.0 : 64.0;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final feedbackDuration = reduced
        ? Duration.zero
        : const Duration(milliseconds: 180);
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              CustomerHomeAppearance.of(context).loginWash,
              CustomerHomeAppearance.of(context).canvas,
            ],
            stops: [0, .34],
          ),
        ),
        child: SizedBox.expand(
          child: SafeArea(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
              padding: EdgeInsets.fromLTRB(
                compact ? 16 : 20,
                compact ? 12 : 44,
                compact ? 16 : 20,
                24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: CustomerHomeAppearance.of(context).accentWash,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(
                            CustomerHomeAppearance.of(context).isDark ? 4 : 0,
                          ),
                          child: Image.asset(
                            'assets/images/autocare_logo.png',
                            color: CustomerHomeAppearance.of(context).accent,
                            width: mark,
                            height: mark,
                            excludeFromSemantics: true,
                            filterQuality: FilterQuality.medium,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FittedBox(
                          alignment: AlignmentDirectional.centerStart,
                          fit: BoxFit.scaleDown,
                          child: Text(
                            context.tr('AutoCare'),
                            style: theme.textTheme.headlineMedium?.copyWith(
                              color: CustomerHomeAppearance.of(context).accent,
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      const AppearanceButton(),
                    ],
                  ),
                  SizedBox(height: compact ? 4 : 8),
                  Text(
                    context.tr('Sign in to access your AutoCare services.'),
                    style: theme.textTheme.bodySmall,
                  ),
                  SizedBox(height: compact ? 12 : 22),
                  Container(
                    decoration: CustomerHomeAppearance.of(context).panel,
                    padding: EdgeInsets.all(compact ? 14 : 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          key: const Key('login_username_field'),
                          controller: _usernameController,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          enableSuggestions: false,
                          decoration: InputDecoration(
                            focusedBorder: OutlineInputBorder(
                              borderSide: BorderSide(
                                color: CustomerHomeAppearance.of(context)
                                    .inServiceFg,
                                width: 2,
                              ),
                            ),
                            prefixIcon: const Icon(Icons.person_outline),
                            labelText: context.tr('Username'),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        SizedBox(height: compact ? 10 : 14),
                        TextField(
                          key: const Key('login_password_field'),
                          controller: _passwordController,
                          obscureText: true,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submitting ? null : _submit(),
                          decoration: InputDecoration(
                            focusedBorder: OutlineInputBorder(
                              borderSide: BorderSide(
                                color: CustomerHomeAppearance.of(context)
                                    .inServiceFg,
                                width: 2,
                              ),
                            ),
                            prefixIcon: const Icon(Icons.lock_outline),
                            labelText: context.tr('Password'),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            key: const Key('login_error_banner'),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: CustomerHomeAppearance.of(context)
                                  .errorSurface,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              context.errorText(_errorMessage!),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: CustomerHomeAppearance.of(context).error,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                        SizedBox(height: compact ? 12 : 18),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: CustomerHomeAppearance.of(context)
                                .ctaGradient,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: CustomerHomeAppearance.of(context)
                                .ctaShadows,
                          ),
                          child: FilledButton(
                            key: const Key('login_submit_button'),
                            style: FilledButton.styleFrom(
                              animationDuration: feedbackDuration,
                              overlayColor: CustomerHomeAppearance.of(context)
                                  .onAction,
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              surfaceTintColor: Colors.transparent,
                            ),
                            onPressed: _submitting ? null : _submit,
                            child: Text(
                              context.tr(
                                _submitting ? 'Signing in…' : 'Sign In',
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: compact ? 0 : 4),
                  if (_activated)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          context.tr(
                            _reset
                                ? 'Password reset. Sign in with your new password.'
                                : 'Account activated. Sign in with your chosen password.',
                          ),
                        ),
                      ),
                    ),
                  if (widget.activationRepository != null)
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        TextButton(
                          key: const Key('open_owner_activation'),
                          style: TextButton.styleFrom(
                            animationDuration: feedbackDuration,
                            foregroundColor: CustomerHomeAppearance.of(context)
                                .inServiceFg,
                          ),
                          onPressed: _submitting ? null : _openActivation,
                          child: Text(context.tr('Activate account')),
                        ),
                        TextButton(
                          onPressed: _submitting
                              ? null
                              : () => _openActivation(recovery: true),
                          child: Text(context.tr('Forgot password?')),
                        ),
                      ],
                    ),
                  SizedBox(height: compact ? 4 : 12),
                  OutlinedButton(
                    key: const Key('open_demo_mode_button'),
                    style: OutlinedButton.styleFrom(
                      animationDuration: feedbackDuration,
                      foregroundColor: CustomerHomeAppearance.of(context)
                          .accent,
                      backgroundColor: CustomerHomeAppearance.of(context)
                          .surface,
                      side: BorderSide(
                        color: CustomerHomeAppearance.of(context).border,
                      ),
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: widget.onOpenDemoMode,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.tune_rounded, size: 20),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.tr('Explore Demo Mode'),
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              Text(
                                context.tr('Uses sample data'),
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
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

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../i18n.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_layout.dart';
import '../widgets/brand_logo.dart';
import '../widgets/ui.dart';

class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key});

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final List<TextEditingController> _controllers = List.generate(
    4,
    (_) => TextEditingController(),
  );
  final List<FocusNode> _nodes = List.generate(4, (_) => FocusNode());
  Timer? _timer;
  int _seconds = 45;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _startTimer();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _nodes.first.requestFocus();
    });
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_seconds <= 0) {
        timer.cancel();
        return;
      }
      setState(() => _seconds--);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final controller in _controllers) {
      controller.dispose();
    }
    for (final node in _nodes) {
      node.dispose();
    }
    super.dispose();
  }

  String get _code => _controllers.map((c) => c.text).join();

  Future<void> _verify() async {
    FocusScope.of(context).unfocus();
    if (_code.length != 4) {
      showAppSnack(
        context,
        tr(context, 'enterFullCode'),
        icon: Icons.info_outline_rounded,
      );
      return;
    }
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    AppScope.of(context).signIn();
    Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false);
  }

  void _resend() {
    if (_seconds > 0) return;
    for (final controller in _controllers) {
      controller.clear();
    }
    setState(() => _seconds = 45);
    _startTimer();
    showAppSnack(
      context,
      tr(context, 'codeResent'),
      icon: Icons.mark_email_read_outlined,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AuthPage(
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          const Center(child: BrandEmblem(size: 58, glow: true)),
          const SizedBox(height: 22),
          Text(tr(context, 'otpTitle'), style: context.text.headlineSmall),
          const SizedBox(height: 6),
          Text(tr(context, 'otpSubtitle'), style: context.text.bodyMedium),
          const SizedBox(height: 28),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < 4; i++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(end: i == 3 ? 0 : 10),
                    child: _OtpBox(
                      controller: _controllers[i],
                      focusNode: _nodes[i],
                      onChanged: (value) {
                        setState(() {});
                        if (value.isNotEmpty && i < 3) {
                          _nodes[i + 1].requestFocus();
                        }
                      },
                      onBackspace: () {
                        if (i > 0) _nodes[i - 1].requestFocus();
                      },
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _seconds == 0 ? Icons.refresh_rounded : Icons.timer_outlined,
                size: 15,
                color: c.textSecondary,
              ),
              const SizedBox(width: 6),
              if (_seconds == 0)
                TextButton(
                  onPressed: _resend,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    tr(context, 'resend'),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: c.gold,
                    ),
                  ),
                )
              else
                Text(
                  '${tr(context, 'resendIn')} 0:${_seconds.toString().padLeft(2, '0')}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: c.textSecondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 22),
          GoldButton(
            label: tr(context, 'verifyContinue'),
            onTap: _verify,
            busy: _busy,
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              tr(context, 'otpHint'),
              style: TextStyle(
                fontSize: 10.5,
                color: c.textSecondary.withValues(alpha: 0.8),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OtpBox extends StatelessWidget {
  const _OtpBox({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onBackspace,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onBackspace;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return KeyboardListener(
      focusNode: FocusNode(),
      onKeyEvent: (event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.backspace &&
            controller.text.isEmpty) {
          onBackspace();
        }
      },
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        maxLength: 1,
        style: TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w800,
          color: c.textPrimary,
        ),
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: onChanged,
        decoration: InputDecoration(
          counterText: '',
          filled: true,
          fillColor: c.surface,
          contentPadding: const EdgeInsets.symmetric(vertical: 16),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: c.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: c.gold, width: 1.6),
          ),
        ),
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../i18n.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_layout.dart';
import '../widgets/ui.dart';

class BiometricScreen extends StatefulWidget {
  const BiometricScreen({super.key});

  @override
  State<BiometricScreen> createState() => _BiometricScreenState();
}

class _BiometricScreenState extends State<BiometricScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scan = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  bool _faceMode = true;
  bool _initialised = false;
  bool _scanning = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialised) {
      final state = AppScope.of(context);
      _faceMode = !context.isDarkMode && !state.isArabic;
      _initialised = true;
    }
  }

  @override
  void dispose() {
    _scan.dispose();
    super.dispose();
  }

  Future<void> _authenticate() async {
    if (_scanning) return;
    setState(() => _scanning = true);
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    if (!mounted) return;
    AppScope.of(context).signIn();
    Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final state = AppScope.of(context);

    return AuthPage(
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const SizedBox(height: 14),
          Text(
            _faceMode
                ? tr(context, 'biometricTitle')
                : tr(context, 'biometricTitle'),
            textAlign: TextAlign.center,
            style: context.text.headlineSmall,
          ),
          const SizedBox(height: 6),
          Text(
            tr(context, 'biometricSubtitle'),
            textAlign: TextAlign.center,
            style: context.text.bodyMedium,
          ),
          const SizedBox(height: 28),
          GestureDetector(
            onTap: _authenticate,
            child: AnimatedBuilder(
              animation: _scan,
              builder: (context, _) {
                return SizedBox(
                  width: 236,
                  height: 236,
                  child: CustomPaint(
                    painter: _ScannerPainter(
                      t: _scan.value,
                      gold: c.gold,
                      soft: c.gold.withValues(alpha: 0.35),
                      scanning: _scanning,
                    ),
                    child: Center(
                      child: _faceMode
                          ? _FaceTarget(scanning: _scanning, gold: c.gold)
                          : _FingerTarget(scanning: _scanning, gold: c.gold),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _MethodChip(
                label: tr(context, 'fingerprint'),
                icon: Icons.fingerprint_rounded,
                selected: !_faceMode,
                onTap: () => setState(() => _faceMode = false),
              ),
              const SizedBox(width: 8),
              _MethodChip(
                label: 'Face ID',
                icon: Icons.face_retouching_natural_rounded,
                selected: _faceMode,
                onTap: () => setState(() => _faceMode = true),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            _scanning
                ? tr(context, 'scanning')
                : _faceMode
                ? tr(context, 'useFaceId')
                : tr(context, 'touchScanner'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 26),
          Text(tr(context, 'orAlternativePin'), style: context.text.bodySmall),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 4; i++)
                GestureDetector(
                  onTap: _authenticate,
                  child: Container(
                    width: 11,
                    height: 11,
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < 2 ? c.gold : Colors.transparent,
                      border: Border.all(
                        color: i < 2
                            ? c.gold
                            : c.textSecondary.withValues(alpha: 0.5),
                        width: 1.4,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 28),
          GoldButton(
            label: tr(context, 'signIn'),
            icon: _faceMode
                ? Icons.face_retouching_natural_rounded
                : Icons.fingerprint_rounded,
            onTap: _authenticate,
            busy: _scanning,
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: () =>
                Navigator.of(context).pushReplacementNamed('/login'),
            icon: Icon(
              Icons.password_rounded,
              size: 18,
              color: c.textSecondary,
            ),
            label: Text(
              tr(context, 'signInWithPassword'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: c.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${tr(context, 'welcomeBack').split(',').first}, ${state.displayName}',
            style: context.text.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _FaceTarget extends StatelessWidget {
  const _FaceTarget({required this.scanning, required this.gold});
  final bool scanning;
  final Color gold;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 74,
          height: 74,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c.surface,
            border: Border.all(
              color: c.gold.withValues(alpha: 0.45),
              width: 1.4,
            ),
          ),
          child: Icon(Icons.person_rounded, size: 44, color: c.textSecondary),
        ),
        const SizedBox(height: 10),
        AnimatedOpacity(
          opacity: scanning ? 0.9 : 0.55,
          duration: const Duration(milliseconds: 220),
          child: Icon(
            Icons.face_retouching_natural_rounded,
            size: 40,
            color: gold,
          ),
        ),
      ],
    );
  }
}

class _FingerTarget extends StatelessWidget {
  const _FingerTarget({required this.scanning, required this.gold});
  final bool scanning;
  final Color gold;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: scanning ? 0.94 : 1,
      duration: const Duration(milliseconds: 400),
      child: Icon(Icons.fingerprint_rounded, size: 96, color: gold),
    );
  }
}

class _MethodChip extends StatelessWidget {
  const _MethodChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? c.gold.withValues(alpha: 0.12) : c.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? c.gold.withValues(alpha: 0.5) : c.border,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 15, color: selected ? c.gold : c.textSecondary),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: selected ? c.gold : c.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScannerPainter extends CustomPainter {
  _ScannerPainter({
    required this.t,
    required this.gold,
    required this.soft,
    required this.scanning,
  });

  final double t;
  final Color gold;
  final Color soft;
  final bool scanning;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 8;

    // Corner brackets.
    final bracket = Paint()
      ..color = gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    const len = 26.0;
    final corners = [
      (Offset(4, 4), 1, 1),
      (Offset(size.width - 4, 4), -1, 1),
      (Offset(4, size.height - 4), 1, -1),
      (Offset(size.width - 4, size.height - 4), -1, -1),
    ];
    for (final corner in corners) {
      final p = corner.$1;
      final ox = corner.$2;
      final oy = corner.$3;
      canvas.drawLine(p, p + Offset(len * ox, 0), bracket);
      canvas.drawLine(p, p + Offset(0, len * oy), bracket);
    }

    // Dashed scanner circle.
    final dashPaint = Paint()
      ..color = soft.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    const segments = 44;
    for (var i = 0; i < segments; i++) {
      if (i % 2 == 0) continue;
      final start = (math.pi * 2 / segments) * i;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius * 0.82),
        start,
        math.pi * 2 / segments * 0.55,
        false,
        dashPaint,
      );
    }

    // Animated scan ring.
    final arcRect = Rect.fromCircle(center: center, radius: radius * 0.74);
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        colors: [
          gold.withValues(alpha: 0.0),
          gold.withValues(alpha: 0.4),
          gold,
        ],
        transform: GradientRotation(t * math.pi * 2),
      ).createShader(arcRect);
    canvas.drawArc(arcRect, t * math.pi * 2, math.pi * 0.9, false, arcPaint);

    // Scan line.
    final lineY =
        size.height * (0.28 + 0.44 * (0.5 + 0.5 * math.sin(t * math.pi * 2)));
    final lineRect = Rect.fromLTWH(
      radius * 0.3,
      lineY - 10,
      size.width * 0.7,
      20,
    );
    final linePaint = Paint()
      ..shader = LinearGradient(
        colors: [
          gold.withValues(alpha: 0.0),
          gold.withValues(alpha: scanning ? 0.55 : 0.28),
          gold.withValues(alpha: 0.0),
        ],
      ).createShader(lineRect);
    canvas.drawRect(
      Rect.fromLTWH(lineRect.left, lineY, lineRect.width, 1.4),
      linePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ScannerPainter old) =>
      old.t != t || old.scanning != scanning || old.gold != gold;
}

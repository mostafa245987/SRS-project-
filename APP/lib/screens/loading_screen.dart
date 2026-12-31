import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../i18n.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_layout.dart';
import '../widgets/brand_logo.dart';
import '../widgets/ui.dart';

class LoadingScreen extends StatefulWidget {
  const LoadingScreen({super.key});

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 6200),
  )..forward();
  Timer? _navigateTimer;

  static const List<String> _steps = [
    'connecting',
    'readingEcu',
    'syncingObd',
    'preparing',
  ];

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTick);
    _navigateTimer = Timer(const Duration(milliseconds: 6500), _goNext);
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  void _goNext() {
    if (!mounted) return;
    final authed = AppScope.of(context).isAuthenticated;
    Navigator.of(context).pushReplacementNamed(authed ? '/home' : '/login');
  }

  @override
  void dispose() {
    _navigateTimer?.cancel();
    _controller.removeListener(_onTick);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final value = _controller.value;
    final stepIndex = (value * _steps.length).floor().clamp(
      0,
      _steps.length - 1,
    );
    final percent = (value * 100).round();

    return Scaffold(
      backgroundColor: c.bg,
      body: AuthBackdrop(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              children: [
                const Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: QuickToggles(),
                ),
                const Spacer(flex: 3),
                SizedBox(
                  width: 168,
                  height: 168,
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, child) {
                      return CustomPaint(
                        painter: _OrbitPainter(
                          progress: _controller.value * math.pi * 2,
                          gold: c.gold,
                          track: c.border,
                        ),
                        child: child,
                      );
                    },
                    child: const Center(
                      child: BrandEmblem(size: 74, glow: true),
                    ),
                  ),
                ),
                const SizedBox(height: 36),
                Text(
                  tr(context, _steps[stepIndex]),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'AutoCare',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                    color: c.gold,
                  ),
                ),
                const SizedBox(height: 26),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          height: 6,
                          color: c.surfaceAlt,
                          alignment: AlignmentDirectional.centerStart,
                          child: FractionallySizedBox(
                            widthFactor: value,
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    c.gold.withValues(alpha: 0.7),
                                    c.gold,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 34,
                      child: Text(
                        '$percent%',
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  tr(context, 'preparingSub'),
                  style: context.text.bodySmall,
                ),
                const Spacer(flex: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.shield_outlined,
                      size: 14,
                      color: c.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      tr(context, 'secureConnection'),
                      style: TextStyle(
                        fontSize: 10.5,
                        color: c.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  _OrbitPainter({
    required this.progress,
    required this.gold,
    required this.track,
  });

  final double progress;
  final Color gold;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 10;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = track,
    );
    canvas.drawCircle(
      center,
      radius - 12,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = track.withValues(alpha: 0.6),
    );

    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        colors: [
          gold.withValues(alpha: 0.0),
          gold.withValues(alpha: 0.55),
          gold,
        ],
        transform: GradientRotation(progress),
      ).createShader(rect);
    canvas.drawArc(rect, progress, math.pi * 1.25, false, arc);

    // Orbiting dots.
    for (var i = 0; i < 3; i++) {
      final angle = progress + i * (math.pi * 2 / 3);
      final dot = Offset(
        center.dx + (radius - 6) * math.cos(angle),
        center.dy + (radius - 6) * math.sin(angle),
      );
      canvas.drawCircle(
        dot,
        i == 0 ? 3.4 : 2.2,
        Paint()..color = gold.withValues(alpha: i == 0 ? 0.95 : 0.45),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _OrbitPainter old) =>
      old.progress != progress || old.gold != gold;
}

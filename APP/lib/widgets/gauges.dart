import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Circular gold health gauge (260° arc).
class HealthGauge extends StatelessWidget {
  const HealthGauge({
    super.key,
    required this.percent,
    required this.center,
    this.size = 220,
    this.trackWidth = 9,
  });

  final double percent;
  final Widget center;
  final double size;
  final double trackWidth;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: (percent / 100).clamp(0.0, 1.0)),
      duration: const Duration(milliseconds: 1100),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) {
        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                c.gold.withValues(alpha: 0.10),
                c.gold.withValues(alpha: 0.0),
              ],
              radius: 0.72,
            ),
          ),
          child: CustomPaint(
            painter: _HealthGaugePainter(
              progress: value,
              gold: c.gold,
              goldSoft: c.goldSoft,
              track: c.border,
              trackWidth: trackWidth,
            ),
            child: Center(child: center),
          ),
        );
      },
    );
  }
}

class _HealthGaugePainter extends CustomPainter {
  _HealthGaugePainter({
    required this.progress,
    required this.gold,
    required this.goldSoft,
    required this.track,
    required this.trackWidth,
  });

  final double progress;
  final Color gold;
  final Color goldSoft;
  final Color track;
  final double trackWidth;

  static const double start = math.pi * 0.78;
  static const double sweep = math.pi * 1.44;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - trackWidth;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = trackWidth
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(rect, start, sweep, false, trackPaint);

    if (progress > 0) {
      final glow = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = trackWidth * 2.6
        ..strokeCap = StrokeCap.round
        ..color = gold.withValues(alpha: 0.14)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
      canvas.drawArc(rect, start, sweep * progress, false, glow);

      final arcPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = trackWidth
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          colors: [gold.withValues(alpha: 0.7), gold, goldSoft],
          transform: const GradientRotation(start),
        ).createShader(rect);
      canvas.drawArc(rect, start, sweep * progress, false, arcPaint);

      final endAngle = start + sweep * progress;
      final end = Offset(
        center.dx + radius * math.cos(endAngle),
        center.dy + radius * math.sin(endAngle),
      );
      canvas.drawCircle(end, trackWidth * 0.55, Paint()..color = goldSoft);
      canvas.drawCircle(
        end,
        trackWidth * 1.9,
        Paint()
          ..color = gold.withValues(alpha: 0.22)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HealthGaugePainter old) =>
      old.progress != progress ||
      old.gold != gold ||
      old.track != track ||
      old.trackWidth != trackWidth;
}

/// Half-circle mini gauge used for engine temperature.
class ArcGauge extends StatelessWidget {
  const ArcGauge({
    super.key,
    required this.value,
    required this.label,
    required this.valueText,
    this.size = 118,
  });

  final double value;
  final String label;
  final String valueText;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, animated, _) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: size,
              height: size * 0.64,
              child: CustomPaint(
                painter: _ArcPainter(
                  progress: animated,
                  gold: c.gold,
                  track: c.border,
                ),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        valueText,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary,
                          height: 1.1,
                        ),
                      ),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 9.5,
                          color: c.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ArcPainter extends CustomPainter {
  _ArcPainter({
    required this.progress,
    required this.gold,
    required this.track,
  });

  final double progress;
  final Color gold;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height - 4);
    final radius = size.width / 2 - 8;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(rect, math.pi, math.pi, false, base);
    final active = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..color = gold;
    canvas.drawArc(rect, math.pi, math.pi * progress, false, active);
  }

  @override
  bool shouldRepaint(covariant _ArcPainter old) =>
      old.progress != progress || old.gold != gold;
}

/// Radar scan visual for smart diagnostics.
class RadarScan extends StatefulWidget {
  const RadarScan({
    super.key,
    required this.scanning,
    this.size = 190,
    this.child,
  });

  final bool scanning;
  final double size;
  final Widget? child;

  @override
  State<RadarScan> createState() => _RadarScanState();
}

class _RadarScanState extends State<RadarScan>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  );

  @override
  void initState() {
    super.initState();
    if (widget.scanning) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant RadarScan oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.scanning && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.scanning && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0.35;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return CustomPaint(
            painter: _RadarPainter(
              angle: _controller.value * math.pi * 2,
              gold: c.gold,
              track: c.border,
              scanning: widget.scanning,
            ),
            child: Center(child: widget.child),
          );
        },
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  _RadarPainter({
    required this.angle,
    required this.gold,
    required this.track,
    required this.scanning,
  });

  final double angle;
  final Color gold;
  final Color track;
  final bool scanning;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = size.width / 2;
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = track;

    for (var i = 1; i <= 4; i++) {
      canvas.drawCircle(center, maxR * i / 4.4, ringPaint);
    }
    for (var i = 0; i < 6; i++) {
      final a = math.pi * 2 / 6 * i;
      canvas.drawLine(
        center,
        Offset(center.dx + maxR * math.cos(a), center.dy + maxR * math.sin(a)),
        ringPaint..color = track.withValues(alpha: 0.6),
      );
      ringPaint.color = track;
    }

    if (scanning) {
      final rect = Rect.fromCircle(center: center, radius: maxR * 0.92);
      final sweepPaint = Paint()
        ..shader = SweepGradient(
          startAngle: angle - 1.1,
          endAngle: angle,
          colors: [gold.withValues(alpha: 0.0), gold.withValues(alpha: 0.34)],
          stops: const [0.0, 1.0],
        ).createShader(rect)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(center, maxR * 0.92, sweepPaint);

      final linePaint = Paint()
        ..color = gold
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        center,
        Offset(
          center.dx + maxR * 0.92 * math.cos(angle),
          center.dy + maxR * 0.92 * math.sin(angle),
        ),
        linePaint,
      );

      final blips = [(0.55, 2.1), (0.72, 4.4), (0.42, 5.4)];
      for (final blip in blips) {
        final r = maxR * blip.$1;
        final a = blip.$2;
        canvas.drawCircle(
          Offset(center.dx + r * math.cos(a), center.dy + r * math.sin(a)),
          2.4,
          Paint()..color = gold.withValues(alpha: 0.75),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RadarPainter old) =>
      old.angle != angle || old.scanning != scanning || old.gold != gold;
}

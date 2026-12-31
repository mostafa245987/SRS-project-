import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Gold gear-and-car emblem used across the app.
class BrandEmblem extends StatelessWidget {
  const BrandEmblem({super.key, this.size = 64, this.glow = false});

  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: size,
      height: size,
      decoration: glow
          ? BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: c.gold.withValues(alpha: 0.28),
                  blurRadius: size * 0.45,
                  spreadRadius: 1,
                ),
              ],
            )
          : null,
      child: CustomPaint(painter: _EmblemPainter(c.gold, c.bg, size)),
    );
  }
}

class _EmblemPainter extends CustomPainter {
  _EmblemPainter(this.gold, this.badgeFill, this.size);

  final Color gold;
  final Color badgeFill;
  final double size;

  @override
  void paint(Canvas canvas, Size canvasSize) {
    final center = Offset(canvasSize.width / 2, canvasSize.height / 2);
    final r = canvasSize.width / 2;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = gold;

    // Gear teeth.
    const teeth = 12;
    final toothPaint = Paint()..color = gold;
    final toothW = r * 0.13;
    final toothH = r * 0.20;
    for (var i = 0; i < teeth; i++) {
      final angle = (math.pi * 2 / teeth) * i;
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(angle);
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(0, -r * 0.90),
          width: toothW,
          height: toothH,
        ),
        Radius.circular(toothW * 0.3),
      );
      canvas.drawRRect(rect, toothPaint);
      canvas.restore();
    }

    // Outer ring.
    stroke.strokeWidth = r * 0.10;
    canvas.drawCircle(center, r * 0.80, stroke);

    // Inner badge.
    final inner = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          badgeFill.withValues(alpha: 0.96),
          Color.lerp(badgeFill, gold, 0.18)!,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: r * 0.72));
    canvas.drawCircle(center, r * 0.72, inner);

    stroke.strokeWidth = r * 0.045;
    canvas.drawCircle(center, r * 0.72, stroke);

    // Side-view car silhouette inside the badge.
    canvas.save();
    canvas.translate(center.dx, center.dy + r * 0.03);
    final s = r * 0.80;
    final car = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.075
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = gold;

    // Body with cabin and hood.
    final body = Path()
      ..moveTo(-s * 0.62, s * 0.10)
      ..lineTo(-s * 0.56, -s * 0.04)
      ..quadraticBezierTo(-s * 0.52, -s * 0.12, -s * 0.38, -s * 0.15)
      ..lineTo(-s * 0.24, -s * 0.40)
      ..quadraticBezierTo(-s * 0.20, -s * 0.48, -s * 0.08, -s * 0.48)
      ..lineTo(s * 0.16, -s * 0.48)
      ..quadraticBezierTo(s * 0.28, -s * 0.47, s * 0.34, -s * 0.30)
      ..lineTo(s * 0.50, -s * 0.24)
      ..quadraticBezierTo(s * 0.62, -s * 0.21, s * 0.62, -s * 0.06)
      ..lineTo(s * 0.62, s * 0.12)
      ..lineTo(-s * 0.62, s * 0.12)
      ..close();
    canvas.drawPath(body, car);

    // Windows.
    final glass = Paint()
      ..style = PaintingStyle.fill
      ..color = gold.withValues(alpha: 0.42);
    final frontWindow = Path()
      ..moveTo(-s * 0.20, -s * 0.18)
      ..lineTo(-s * 0.13, -s * 0.37)
      ..lineTo(-s * 0.03, -s * 0.40)
      ..lineTo(-s * 0.03, -s * 0.18)
      ..close();
    final rearWindow = Path()
      ..moveTo(s * 0.03, -s * 0.18)
      ..lineTo(s * 0.03, -s * 0.40)
      ..lineTo(s * 0.15, -s * 0.39)
      ..lineTo(s * 0.25, -s * 0.18)
      ..close();
    canvas.drawPath(frontWindow, glass);
    canvas.drawPath(rearWindow, glass);

    // Wheels.
    final wheel = Paint()
      ..style = PaintingStyle.fill
      ..color = gold;
    final hub = Paint()
      ..style = PaintingStyle.fill
      ..color = Color.lerp(badgeFill, gold, 0.1)!;
    canvas.drawCircle(Offset(-s * 0.34, s * 0.12), s * 0.17, wheel);
    canvas.drawCircle(Offset(s * 0.36, s * 0.12), s * 0.17, wheel);
    canvas.drawCircle(Offset(-s * 0.34, s * 0.12), s * 0.07, hub);
    canvas.drawCircle(Offset(s * 0.36, s * 0.12), s * 0.07, hub);

    // Headlight.
    car.strokeWidth = s * 0.06;
    canvas.drawLine(
      Offset(-s * 0.60, -s * 0.01),
      Offset(-s * 0.44, -s * 0.04),
      car,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _EmblemPainter old) =>
      old.gold != gold || old.badgeFill != badgeFill || old.size != size;
}

/// Emblem + wordmark used on splash and auth screens.
class BrandLockup extends StatelessWidget {
  const BrandLockup({
    super.key,
    this.emblemSize = 72,
    this.showArabic = true,
    this.align = CrossAxisAlignment.center,
    this.glow = true,
  });

  final double emblemSize;
  final bool showArabic;
  final CrossAxisAlignment align;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: align,
      mainAxisSize: MainAxisSize.min,
      children: [
        BrandEmblem(size: emblemSize, glow: glow),
        SizedBox(height: emblemSize * 0.16),
        Text(
          'AutoCare',
          style: TextStyle(
            color: c.gold,
            fontSize: emblemSize * 0.44,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            height: 1.1,
          ),
        ),
        if (showArabic)
          Text(
            'أوتو كير',
            style: TextStyle(
              color: c.gold,
              fontFamily: 'Cairo',
              fontSize: emblemSize * 0.25,
              fontWeight: FontWeight.w700,
              height: 1.5,
            ),
          ),
      ],
    );
  }
}

/// Small crest used in headers.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 38});
  final double size;

  @override
  Widget build(BuildContext context) {
    return BrandEmblem(size: size);
  }
}

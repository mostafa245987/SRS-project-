import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Stylised, offline map surface with pins. The app has no map SDK wired yet,
/// so this keeps the layout faithful without adding a backend dependency.
class DriveMap extends StatelessWidget {
  const DriveMap({
    super.key,
    this.height = 200,
    this.points = const [],
    this.selectedIndex,
    this.showVehicle = true,
    this.radius = 18,
    this.overlay,
  });

  final double height;
  final List<Offset> points;
  final int? selectedIndex;
  final bool showVehicle;
  final double radius;
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _MapPainter(
                  background: c.surfaceAlt,
                  surface: c.surface,
                  road: context.isDarkMode
                      ? const Color(0xFF243146)
                      : const Color(0xFFE7EDF5),
                  block: context.isDarkMode
                      ? const Color(0xFF1A2435)
                      : const Color(0xFFEEF3F9),
                  border: c.gold,
                  pin: c.gold,
                  pinSelected: c.goldSoft,
                  vehicle: c.textPrimary,
                  dark: context.isDarkMode,
                  points: points,
                  selectedIndex: selectedIndex,
                  showVehicle: showVehicle,
                ),
              ),
            ),
            if (overlay != null) Positioned.fill(child: overlay!),
          ],
        ),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter({
    required this.background,
    required this.surface,
    required this.road,
    required this.block,
    required this.border,
    required this.pin,
    required this.pinSelected,
    required this.vehicle,
    required this.dark,
    required this.points,
    required this.selectedIndex,
    required this.showVehicle,
  });

  final Color background;
  final Color surface;
  final Color road;
  final Color block;
  final Color border;
  final Color pin;
  final Color pinSelected;
  final Color vehicle;
  final bool dark;
  final List<Offset> points;
  final int? selectedIndex;
  final bool showVehicle;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = background);

    // City blocks.
    final blockPaint = Paint()..color = block;
    final cols = 5;
    final rows = 4;
    final cellW = size.width / cols;
    final cellH = size.height / rows;
    for (var i = 0; i < cols; i++) {
      for (var j = 0; j < rows; j++) {
        if ((i + j) % 3 == 0) continue;
        final rect = Rect.fromLTWH(
          i * cellW + 6,
          j * cellH + 6,
          cellW - 12,
          cellH - 12,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(4)),
          blockPaint,
        );
      }
    }

    // Roads.
    final minor = Paint()
      ..color = road
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    for (var i = 1; i < cols; i++) {
      canvas.drawLine(
        Offset(cellW * i, 0),
        Offset(cellW * i, size.height),
        minor,
      );
    }
    for (var j = 1; j < rows; j++) {
      canvas.drawLine(
        Offset(0, cellH * j),
        Offset(size.width, cellH * j),
        minor,
      );
    }

    // Diagonal avenue.
    final avenue = Paint()
      ..color = road
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    final avenuePath = Path()
      ..moveTo(-20, size.height * 0.85)
      ..quadraticBezierTo(
        size.width * 0.4,
        size.height * 0.55,
        size.width + 20,
        size.height * 0.15,
      );
    canvas.drawPath(avenuePath, avenue);

    final lane = Paint()
      ..color = surface.withValues(alpha: dark ? 0.5 : 0.9)
      ..strokeWidth = 1.2;
    canvas.drawPath(avenuePath, lane);

    // Pins.
    for (var i = 0; i < points.length; i++) {
      final p = Offset(points[i].dx * size.width, points[i].dy * size.height);
      final selected = selectedIndex == i;
      _drawPin(canvas, p, selected);
    }

    if (showVehicle) {
      _drawVehicle(canvas, Offset(size.width * 0.5, size.height * 0.54));
    }
  }

  void _drawPin(Canvas canvas, Offset p, bool selected) {
    final color = selected ? pinSelected : pin;
    if (selected) {
      canvas.drawCircle(p, 22, Paint()..color = color.withValues(alpha: 0.20));
    }
    final pinPath = Path()
      ..moveTo(p.dx, p.dy)
      ..cubicTo(p.dx - 13, p.dy - 16, p.dx - 11, p.dy - 30, p.dx, p.dy - 30)
      ..cubicTo(p.dx + 11, p.dy - 30, p.dx + 13, p.dy - 16, p.dx, p.dy);
    canvas.drawPath(
      pinPath,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      pinPath,
      Paint()
        ..color = background
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.drawCircle(
      Offset(p.dx, p.dy - 20),
      4.2,
      Paint()..color = background,
    );
  }

  void _drawVehicle(Canvas canvas, Offset p) {
    canvas.drawCircle(p, 18, Paint()..color = border.withValues(alpha: 0.18));
    canvas.drawCircle(
      p,
      11,
      Paint()
        ..color = surface
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(
      p,
      11,
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.drawCircle(p, 4, Paint()..color = border);

    // Direction beam.
    final beam = Paint()
      ..shader = RadialGradient(
        colors: [border.withValues(alpha: 0.25), border.withValues(alpha: 0.0)],
      ).createShader(Rect.fromCircle(center: p, radius: 42));
    canvas.drawCircle(p, 42, beam);
    final angle = -math.pi / 4;
    canvas.drawLine(
      p,
      Offset(p.dx + 26 * math.cos(angle), p.dy + 26 * math.sin(angle)),
      Paint()
        ..color = border.withValues(alpha: 0.4)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _MapPainter old) =>
      old.points != points ||
      old.selectedIndex != selectedIndex ||
      old.dark != dark ||
      old.border != border;
}

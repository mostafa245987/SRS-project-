import '../styles/strings.dart';

import 'package:flutter/material.dart';

import '../storage/mock_customer_home_data.dart';
import '../styles/customer_home_appearance.dart';
import '../utils/app_enums.dart';
import 'service_progress_ring.dart';

/// Matte, studio-lit vehicle visual staged in the lower portion of the navy hero
/// with the subtle decorative gear-inspired arc behind it.
/// Strictly keeps all text off the image and preserves an [imageAssetPath] slot
/// for a later supplied static render with automatic painter fallback.
class StudioVehicleStage extends StatelessWidget {
  const StudioVehicleStage({
    super.key,
    required this.status,
    this.imageAssetPath,
    this.showGearBackdrop = true,
    this.vehicleLabel = 'Vehicle illustration',
  });

  final JobStatus status;
  final String? imageAssetPath;
  final String vehicleLabel;
  final bool showGearBackdrop;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 148,
      width: double.infinity,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          if (showGearBackdrop)
            Positioned.fill(child: HeroGearArcBackdrop(status: status)),
          Positioned(
            left: 12,
            right: 12,
            bottom: 4,
            height: 126,
            child: Semantics(
              label: context.tr(vehicleLabel),
              image: true,
              child: imageAssetPath != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.asset(
                        imageAssetPath!,
                        key: const Key('vehicle_3d_render_image'),
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) =>
                            const _StudioCarCanvas(onDarkBackground: true),
                      ),
                    )
                  : const _StudioCarCanvas(onDarkBackground: true),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact vehicle details component.
/// When [compact] is true (used beneath the navy hero where the car visual is
/// already showcased), renders a slim single-card metadata bar without stacking
/// another prominent card.
class VehicleVisualCard extends StatelessWidget {
  const VehicleVisualCard({
    super.key,
    required this.vehicle,
    this.compact = false,
  });

  final DemoVehicleSummary vehicle;
  final bool compact;

  String _formatOdometer(int km) {
    final digits = km.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      final remaining = digits.length - i;
      buffer.write(digits[i]);
      if (remaining > 1 && remaining % 3 == 1) {
        buffer.write(',');
      }
    }
    return '${buffer.toString()} km';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appearance = CustomerHomeAppearance.of(context);

    if (compact) {
      return Container(
        key: const Key('compact_vehicle_details'),
        decoration: BoxDecoration(
          color: appearance.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: appearance.border),
          boxShadow: appearance.cardShadows,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: appearance.inset,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.directions_car_outlined,
                size: 20,
                color: appearance.accent,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    vehicle.displayName,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 14.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _PlatePill(plateNumber: vehicle.plateNumber),
                      Text(
                        context.tr(_formatOdometer(vehicle.currentOdometerKm)),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: appearance.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: appearance.border),
        boxShadow: appearance.cardShadows,
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final stackVertically = constraints.maxWidth < 290;

            final visual = Container(
              width: stackVertically ? double.infinity : 116,
              height: 68,
              decoration: BoxDecoration(
                color: appearance.isDark || vehicle.imageAssetPath == null
                    ? appearance.inset
                    : const Color(0xFF0A2540),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: appearance.border),
              ),
              clipBehavior: Clip.antiAlias,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: vehicle.imageAssetPath != null
                  ? Image.asset(
                      vehicle.imageAssetPath!,
                      fit: BoxFit.contain,
                      semanticLabel: '${vehicle.displayName} illustration',
                      errorBuilder: (_, _, _) =>
                          _StudioCarCanvas(onDarkBackground: appearance.isDark),
                    )
                  : _StudioCarCanvas(onDarkBackground: appearance.isDark),
            );

            final details = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(vehicle.displayName, style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _PlatePill(plateNumber: vehicle.plateNumber),
                    Text(
                      context.tr(_formatOdometer(vehicle.currentOdometerKm)),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            );

            if (stackVertically) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [visual, const SizedBox(height: 12), details],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                visual,
                const SizedBox(width: 14),
                Expanded(child: details),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PlatePill extends StatelessWidget {
  const _PlatePill({required this.plateNumber});

  final String plateNumber;

  @override
  Widget build(BuildContext context) {
    final appearance = CustomerHomeAppearance.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: appearance.isDark
            ? appearance.inset
            : appearance.accent.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        context.id(plateNumber),
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: appearance.accent,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _StudioCarCanvas extends StatelessWidget {
  const _StudioCarCanvas({required this.onDarkBackground});

  final bool onDarkBackground;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      key: const Key('vehicle_silhouette_canvas'),
      painter: _StudioSedanPainter(onDarkBackground: onDarkBackground),
      size: Size.infinite,
    );
  }
}

/// Dimensional, matte studio-lit sedan side profile with ground shadow,
/// sculpted body shading, recessed glass, and alloy wheel detailing.
class _StudioSedanPainter extends CustomPainter {
  const _StudioSedanPainter({required this.onDarkBackground});

  final bool onDarkBackground;

  @override
  void paint(Canvas canvas, Size size) {
    // Keep a consistent sedan aspect ratio centered inside available bounds.
    final targetAspect = 2.65;
    double drawW = size.width;
    double drawH = drawW / targetAspect;
    if (drawH > size.height) {
      drawH = size.height;
      drawW = drawH * targetAspect;
    }
    final dx = (size.width - drawW) / 2;
    final dy = (size.height - drawH) / 2;

    canvas.save();
    canvas.translate(dx, dy);

    final w = drawW;
    final h = drawH;

    // 1. Soft elliptical ground shadow beneath the chassis.
    canvas.save();
    canvas.translate(w * 0.50, h * 0.86);
    canvas.scale(1.0, 0.16);
    final shadowRadius = w * 0.44;
    final shadowRect = Rect.fromCircle(
      center: Offset.zero,
      radius: shadowRadius,
    );
    final shadowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.black.withValues(alpha: onDarkBackground ? 0.52 : 0.22),
          Colors.black.withValues(alpha: 0.0),
        ],
      ).createShader(shadowRect);
    canvas.drawCircle(Offset.zero, shadowRadius, shadowPaint);
    canvas.restore();

    // 2. Main sedan body path.
    final bodyPath = Path()
      ..moveTo(w * 0.06, h * 0.69)
      ..lineTo(w * 0.075, h * 0.50)
      ..quadraticBezierTo(w * 0.10, h * 0.43, w * 0.21, h * 0.41)
      ..lineTo(w * 0.35, h * 0.21)
      ..quadraticBezierTo(w * 0.49, h * 0.16, w * 0.67, h * 0.21)
      ..lineTo(w * 0.80, h * 0.40)
      ..quadraticBezierTo(w * 0.91, h * 0.42, w * 0.94, h * 0.53)
      ..lineTo(w * 0.935, h * 0.69)
      ..quadraticBezierTo(w * 0.93, h * 0.74, w * 0.87, h * 0.74)
      ..lineTo(w * 0.13, h * 0.74)
      ..quadraticBezierTo(w * 0.065, h * 0.74, w * 0.06, h * 0.69)
      ..close();

    // Matte studio top-down shading.
    final bodyGradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: onDarkBackground
          ? const [
              Color(0xFFD6E0EB), // soft studio key light on roof/hood
              Color(0xFFA9B9CC), // matte silver-slate midtone
              Color(0xFF6B7F96), // grounded lower rocker shade
            ]
          : const [Color(0xFF284B70), Color(0xFF153456), Color(0xFF0A2540)],
      stops: const [0.0, 0.52, 1.0],
    );
    canvas.drawPath(
      bodyPath,
      Paint()
        ..shader = bodyGradient.createShader(Rect.fromLTWH(0, 0, w, h))
        ..style = PaintingStyle.fill,
    );

    // Subtle upper studio rim highlight along roofline & hood.
    final rimPath = Path()
      ..moveTo(w * 0.11, h * 0.44)
      ..quadraticBezierTo(w * 0.16, h * 0.415, w * 0.22, h * 0.41)
      ..lineTo(w * 0.355, h * 0.215)
      ..quadraticBezierTo(w * 0.49, h * 0.168, w * 0.665, h * 0.215);
    canvas.drawPath(
      rimPath,
      Paint()
        ..color = Colors.white.withValues(alpha: onDarkBackground ? 0.55 : 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );

    // 3. Recessed cabin glass with matte studio reflection.
    final glassPath = Path()
      ..moveTo(w * 0.27, h * 0.41)
      ..lineTo(w * 0.38, h * 0.25)
      ..quadraticBezierTo(w * 0.50, h * 0.21, w * 0.64, h * 0.25)
      ..lineTo(w * 0.74, h * 0.41)
      ..close();

    final glassPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: onDarkBackground
            ? const [Color(0xFF2B4664), Color(0xFF132942)]
            : const [Color(0xFF5D85AE), Color(0xFF2B4C6F)],
      ).createShader(Rect.fromLTWH(w * 0.27, h * 0.21, w * 0.47, h * 0.20));
    canvas.drawPath(glassPath, glassPaint);

    // B-pillar divider inside cabin glass.
    canvas.drawLine(
      Offset(w * 0.52, h * 0.23),
      Offset(w * 0.51, h * 0.41),
      Paint()
        ..color = onDarkBackground
            ? const Color(0xFF0F233A)
            : const Color(0xFF0A2540)
        ..strokeWidth = 2.0,
    );

    // Subtle matte shoulder crease line across doors.
    canvas.drawLine(
      Offset(w * 0.16, h * 0.51),
      Offset(w * 0.85, h * 0.50),
      Paint()
        ..color = Colors.white.withValues(alpha: onDarkBackground ? 0.28 : 0.14)
        ..strokeWidth = 1.1
        ..strokeCap = StrokeCap.round,
    );

    // Subtle headlight & taillight markers (restrained, no glow).
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.885, h * 0.48, w * 0.045, h * 0.055),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFFEAF3FF),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.068, h * 0.47, w * 0.036, h * 0.06),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFFC84B4B),
    );

    // 4. Wheel arches, tires, and alloy rims.
    final wheelRadius = h * 0.165;
    final wheelCenters = [
      Offset(w * 0.25, h * 0.72),
      Offset(w * 0.74, h * 0.72),
    ];

    for (final center in wheelCenters) {
      // Dark wheel well arch
      canvas.drawCircle(
        center,
        wheelRadius * 1.18,
        Paint()..color = const Color(0xFF07192C),
      );
      // Matte tire
      canvas.drawCircle(
        center,
        wheelRadius,
        Paint()..color = const Color(0xFF1E2936),
      );
      // Alloy rim
      canvas.drawCircle(
        center,
        wheelRadius * 0.62,
        Paint()
          ..color = onDarkBackground
              ? const Color(0xFFC5D1DF)
              : const Color(0xFFDCE4EE),
      );
      // Inner brake rotor / hub recess
      canvas.drawCircle(
        center,
        wheelRadius * 0.34,
        Paint()..color = const Color(0xFF475B70),
      );
      canvas.drawCircle(
        center,
        wheelRadius * 0.15,
        Paint()..color = const Color(0xFFE6EDF5),
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _StudioSedanPainter oldDelegate) {
    return oldDelegate.onDarkBackground != onDarkBackground;
  }
}

import '../styles/strings.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../styles/app_theme.dart';
import '../styles/customer_home_appearance.dart';
import '../utils/app_enums.dart';

/// Pure presentation model mapping [JobStatus] to the 4-stage AutoCare service
/// lifecycle without fabricating state transitions.
@immutable
class ServiceRingState {
  const ServiceRingState({
    required this.status,
    required this.completedSegments,
    required this.activeSegmentIndex,
    required this.isPaused,
    required this.isCancelled,
    required this.isFullyDelivered,
    required this.centerTitle,
    required this.centerSubtitle,
    required this.accessibilitySummary,
  });

  final JobStatus status;

  /// Number of completed stages out of 4. Always 0 when cancelled.
  final int completedSegments;

  /// Index (0..3) of the current stage, or -1 when cancelled.
  final int activeSegmentIndex;

  /// True only for [JobStatus.waitingForParts], representing a pause rather
  /// than forward progress.
  final bool isPaused;

  /// True only for [JobStatus.cancelled]. Never appears completed.
  final bool isCancelled;

  /// True only when [JobStatus.delivered].
  final bool isFullyDelivered;

  final String centerTitle;
  final String centerSubtitle;
  final String accessibilitySummary;

  static const List<String> stageLabels = [
    'Pending',
    'In Service',
    'Completed',
    'Delivered',
  ];

  factory ServiceRingState.fromStatus(JobStatus status) {
    switch (status) {
      case JobStatus.pending:
        return const ServiceRingState(
          status: JobStatus.pending,
          completedSegments: 1,
          activeSegmentIndex: 0,
          isPaused: false,
          isCancelled: false,
          isFullyDelivered: false,
          centerTitle: 'Pending',
          centerSubtitle: 'Step 1 of 4',
          accessibilitySummary: 'Service progress: Step 1 of 4, Pending.',
        );
      case JobStatus.inService:
        return const ServiceRingState(
          status: JobStatus.inService,
          completedSegments: 2,
          activeSegmentIndex: 1,
          isPaused: false,
          isCancelled: false,
          isFullyDelivered: false,
          centerTitle: 'In Service',
          centerSubtitle: 'Step 2 of 4',
          accessibilitySummary: 'Service progress: Step 2 of 4, In Service.',
        );
      case JobStatus.waitingForParts:
        return const ServiceRingState(
          status: JobStatus.waitingForParts,
          completedSegments: 1,
          activeSegmentIndex: 1,
          isPaused: true,
          isCancelled: false,
          isFullyDelivered: false,
          centerTitle: 'Paused',
          centerSubtitle: 'Waiting for Parts',
          accessibilitySummary:
              'Service paused at Step 2 of 4: Waiting for Parts.',
        );
      case JobStatus.completed:
        return const ServiceRingState(
          status: JobStatus.completed,
          completedSegments: 3,
          activeSegmentIndex: 2,
          isPaused: false,
          isCancelled: false,
          isFullyDelivered: false,
          centerTitle: 'Completed',
          centerSubtitle: 'Step 3 of 4',
          accessibilitySummary:
              'Service progress: Step 3 of 4, Completed and ready for pickup.',
        );
      case JobStatus.delivered:
        return const ServiceRingState(
          status: JobStatus.delivered,
          completedSegments: 4,
          activeSegmentIndex: 3,
          isPaused: false,
          isCancelled: false,
          isFullyDelivered: true,
          centerTitle: 'Delivered',
          centerSubtitle: 'Step 4 of 4',
          accessibilitySummary: 'Service progress: Step 4 of 4, Delivered.',
        );
      case JobStatus.cancelled:
        return const ServiceRingState(
          status: JobStatus.cancelled,
          completedSegments: 0,
          activeSegmentIndex: -1,
          isPaused: false,
          isCancelled: true,
          isFullyDelivered: false,
          centerTitle: 'Cancelled',
          centerSubtitle: 'Not completed',
          accessibilitySummary: 'Service cancelled. Stopped before completion.',
        );
    }
  }
}

/// Decorative gear-inspired arc rendered behind the matte vehicle visual inside
/// the navy hero. Purely visual framing — actual progress is communicated by
/// [ServiceStepRow] below the hero.
class HeroGearArcBackdrop extends StatelessWidget {
  const HeroGearArcBackdrop({super.key, required this.status});

  final JobStatus status;

  @override
  Widget build(BuildContext context) {
    final ringState = ServiceRingState.fromStatus(status);
    return ExcludeSemantics(
      child: CustomPaint(
        key: const Key('hero_gear_arc_canvas'),
        painter: _HeroGearArcPainter(
          state: ringState,
          goldHome: CustomerHomeAppearance.of(context).isGoldHome,
        ),
        size: Size.infinite,
      ),
    );
  }
}

class _HeroGearArcPainter extends CustomPainter {
  const _HeroGearArcPainter({required this.state, required this.goldHome});

  final ServiceRingState state;
  final bool goldHome;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.94);
    final radius = math.min(size.width * 0.42, size.height * 0.86);
    final arcRect = Rect.fromCircle(center: center, radius: radius);

    // One restrained electric-blue radial spotlight (~13% opacity) behind the
    // staged vehicle render. Strictly static — zero animation or pulse.
    final spotlight = goldHome
        ? CustomerHomeAppearance.champagne
        : AppTheme.electricBlue;
    final spotlightGradient = RadialGradient(
      center: const Alignment(0, 0.28),
      radius: 0.72,
      colors: [
        spotlight.withValues(alpha: 0.16),
        spotlight.withValues(alpha: 0.04),
        AppTheme.navy.withValues(alpha: 0.0),
      ],
      stops: const [0.0, 0.48, 1.0],
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = spotlightGradient.createShader(Offset.zero & size),
    );

    // Base upper arch track (180 degrees).
    final baseTrackPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      arcRect,
      math.pi + 0.12,
      math.pi - 0.24,
      false,
      baseTrackPaint,
    );

    // Subtle gear-inspired outer ticks along the upper arch.
    const tickCount = 15;
    final tickPaint = Paint()
      ..color = Colors.white.withValues(alpha: state.isCancelled ? 0.07 : 0.14)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < tickCount; i++) {
      final t = i / (tickCount - 1);
      final angle = math.pi + 0.14 + t * (math.pi - 0.28);
      final inner = Offset(
        center.dx + (radius + 5) * math.cos(angle),
        center.dy + (radius + 5) * math.sin(angle),
      );
      final outer = Offset(
        center.dx + (radius + 10) * math.cos(angle),
        center.dy + (radius + 10) * math.sin(angle),
      );
      canvas.drawLine(inner, outer, tickPaint);
    }

    // Restrained static semantic accent sweep on the arch (never drawn for cancelled).
    if (!state.isCancelled) {
      final Color sweepColor;
      if (state.isPaused) {
        sweepColor = AppTheme.statusDotWaiting.withValues(alpha: 0.60);
      } else if (state.status == JobStatus.completed) {
        sweepColor = AppTheme.statusDotCompleted.withValues(alpha: 0.62);
      } else if (state.status == JobStatus.delivered) {
        sweepColor = AppTheme.statusDotDelivered.withValues(alpha: 0.62);
      } else {
        sweepColor = AppTheme.electricBlue.withValues(alpha: 0.60);
      }

      final accentPaint = Paint()
        ..color = sweepColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round;

      final sweep = (math.pi - 0.24) * (state.completedSegments / 4.0);
      if (state.isPaused) {
        // Completely still dashed pause arc rather than solid active sweep.
        final dash1 = sweep * 0.52;
        canvas.drawArc(arcRect, math.pi + 0.12, dash1, false, accentPaint);
        canvas.drawArc(
          arcRect,
          math.pi + 0.12 + dash1 + 0.14,
          dash1 * 0.55,
          false,
          accentPaint,
        );
      } else {
        canvas.drawArc(arcRect, math.pi + 0.12, sweep, false, accentPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HeroGearArcPainter oldDelegate) {
    return oldDelegate.state != state || oldDelegate.goldHome != goldHome;
  }
}

/// Slim labeled service step row that communicates actual [JobStatus] progress.
/// Adapts gracefully to narrow screens and large text scales without clipping.
class ServiceStepRow extends StatelessWidget {
  const ServiceStepRow({super.key, required this.status, this.detailNote});

  final JobStatus status;
  final String? detailNote;

  @override
  Widget build(BuildContext context) {
    final state = ServiceRingState.fromStatus(status);
    final theme = Theme.of(context);
    final appearance = CustomerHomeAppearance.of(context);
    final scaledBody = MediaQuery.textScalerOf(context).scale(14);

    return Semantics(
      container: true,
      label: context.tr(state.accessibilitySummary),
      child: Container(
        key: const Key('service_step_row'),
        decoration: BoxDecoration(
          color: appearance.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: appearance.border),
          boxShadow: appearance.cardShadows,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final useCompactList =
                    constraints.maxWidth < 310 || scaledBody > 19;

                if (useCompactList) {
                  return _CompactStepList(state: state);
                }

                return _HorizontalStepStrip(state: state);
              },
            ),
            if (state.isPaused) ...[
              const SizedBox(height: 10),
              _StepStatusBanner(
                key: const Key('service_ring_paused_banner'),
                icon: Icons.pause_circle_outline,
                iconKey: const Key('service_ring_paused_icon'),
                backgroundColor: appearance.warningSurface,
                foregroundColor: appearance.warning,
                text: detailNote != null && detailNote!.isNotEmpty
                    ? 'Paused — Waiting for Parts: $detailNote'
                    : 'Paused — Waiting for Parts',
              ),
            ] else if (state.isCancelled) ...[
              const SizedBox(height: 10),
              _StepStatusBanner(
                key: const Key('service_ring_cancelled_banner'),
                icon: Icons.cancel_outlined,
                iconKey: const Key('service_ring_cancelled_icon'),
                backgroundColor: appearance.errorSurface,
                foregroundColor: appearance.error,
                text: detailNote != null && detailNote!.isNotEmpty
                    ? 'Cancelled (not completed): $detailNote'
                    : 'Cancelled — stopped before completion.',
              ),
            ] else if (state.isFullyDelivered) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    key: const Key('service_ring_delivered_icon'),
                    size: 16,
                    color: appearance.accent,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      context.tr('Delivered — service complete.'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: appearance.accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Alias kept so existing references to [ServiceProgressRing] use the slim
/// labeled step row without duplicating logic.
typedef ServiceProgressRing = ServiceStepRow;

class _HorizontalStepStrip extends StatelessWidget {
  const _HorizontalStepStrip({required this.state});

  final ServiceRingState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appearance = CustomerHomeAppearance.of(context);
    final labels = ServiceRingState.stageLabels;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: List.generate(labels.length, (index) {
        final spec = _StepVisualSpec.forIndex(state, index, appearance);
        final isLast = index == labels.length - 1;
        final connectorFilled =
            !state.isCancelled &&
            !state.isPaused &&
            index < state.completedSegments - 1;
        final connectorDoneBeforePause =
            state.isPaused && index < state.completedSegments - 1;

        final connectorRightColor =
            (connectorFilled || connectorDoneBeforePause)
            ? appearance.accent
            : (state.isPaused && index == state.activeSegmentIndex - 1)
            ? appearance.warning
            : appearance.border;

        return Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: index == 0
                        ? const SizedBox.shrink()
                        : Container(
                            height: 2,
                            color:
                                (!state.isCancelled &&
                                    index <= state.activeSegmentIndex)
                                ? (state.isPaused &&
                                          index == state.activeSegmentIndex
                                      ? appearance.warning
                                      : appearance.accent)
                                : appearance.border,
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Icon(spec.icon, size: 18, color: spec.color),
                  ),
                  Expanded(
                    child: isLast
                        ? const SizedBox.shrink()
                        : Container(height: 2, color: connectorRightColor),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                context.tr(labels[index]),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11.5,
                  fontWeight: spec.isEmphasized
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: spec.textColor,
                ),
              ),
              if (spec.sublabel != null) ...[
                const SizedBox(height: 1),
                Text(
                  context.tr(spec.sublabel!),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: spec.sublabelColor,
                  ),
                ),
              ],
            ],
          ),
        );
      }),
    );
  }
}

class _CompactStepList extends StatelessWidget {
  const _CompactStepList({required this.state});

  final ServiceRingState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appearance = CustomerHomeAppearance.of(context);
    final labels = ServiceRingState.stageLabels;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: List.generate(labels.length, (index) {
        final spec = _StepVisualSpec.forIndex(state, index, appearance);
        final suffix = spec.sublabel != null
            ? ' (${context.tr(spec.sublabel!)})'
            : '';

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(spec.icon, size: 17, color: spec.color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${context.tr(labels[index])}$suffix',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 13.5,
                    fontWeight: spec.isEmphasized
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: spec.textColor,
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

class _StepVisualSpec {
  const _StepVisualSpec({
    required this.icon,
    required this.color,
    required this.textColor,
    required this.sublabelColor,
    required this.isEmphasized,
    this.sublabel,
  });

  final IconData icon;
  final Color color;
  final Color textColor;

  /// High-contrast small text color on white surfaces (never electric blue).
  final Color sublabelColor;
  final bool isEmphasized;
  final String? sublabel;

  factory _StepVisualSpec.forIndex(
    ServiceRingState state,
    int index,
    CustomerHomeAppearance appearance,
  ) {
    if (state.isCancelled) {
      return _StepVisualSpec(
        icon: Icons.radio_button_unchecked,
        color: appearance.cancelledMarker,
        textColor: appearance.muted,
        sublabelColor: appearance.muted,
        isEmphasized: false,
      );
    }

    final isPausedStep = state.isPaused && index == state.activeSegmentIndex;
    final isActiveStep =
        !state.isPaused &&
        index == state.activeSegmentIndex &&
        !state.isFullyDelivered;
    final isDoneStep =
        index < state.completedSegments && !isActiveStep && !isPausedStep;

    if (isPausedStep) {
      return _StepVisualSpec(
        icon: Icons.pause_circle_filled,
        color: appearance.warning,
        textColor: appearance.warning,
        sublabelColor: appearance.warning,
        isEmphasized: true,
        sublabel: 'Paused',
      );
    }

    if (isActiveStep) {
      return _StepVisualSpec(
        icon: Icons.adjust_rounded,
        color: appearance.activeMarker,
        textColor: appearance.accent,
        sublabelColor: appearance.accent,
        isEmphasized: true,
        sublabel: 'Current',
      );
    }

    if (isDoneStep) {
      return _StepVisualSpec(
        icon: Icons.check_circle,
        color: appearance.accent,
        textColor: appearance.text,
        sublabelColor: appearance.text,
        isEmphasized: false,
      );
    }

    return _StepVisualSpec(
      icon: Icons.radio_button_unchecked,
      color: appearance.inactiveMarker,
      textColor: appearance.muted,
      sublabelColor: appearance.muted,
      isEmphasized: false,
    );
  }
}

class _StepStatusBanner extends StatelessWidget {
  const _StepStatusBanner({
    super.key,
    required this.icon,
    required this.iconKey,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.text,
  });

  final IconData icon;
  final Key iconKey;
  final Color backgroundColor;
  final Color foregroundColor;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, key: iconKey, size: 17, color: foregroundColor),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.tr(text),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: foregroundColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

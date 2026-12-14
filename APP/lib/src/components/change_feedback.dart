import 'package:flutter/material.dart';

/// Locally emphasizes a changed value without replaying on mount, refresh or
/// return to a retained tab. Never keeps a copy of the old interactive child.
class ChangeFeedback extends StatefulWidget {
  const ChangeFeedback({
    super.key,
    required this.value,
    required this.child,
    this.paused = false,
  });
  final Object value;
  final Widget child;
  final bool paused;
  @override
  State<ChangeFeedback> createState() => _ChangeFeedbackState();
}

class _ChangeFeedbackState extends State<ChangeFeedback>
    with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
    value: 1,
  );
  late final _position = _progress
      .drive(CurveTween(curve: Curves.easeOutCubic))
      .drive(Tween<Offset>(begin: const Offset(0, .065), end: Offset.zero));
  bool _enabled = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _enabled =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (!_enabled && _progress.isAnimating) _progress.value = 1;
  }

  @override
  void didUpdateWidget(ChangeFeedback oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.paused || !_enabled) {
      if (_progress.isAnimating) _progress.value = 1;
    } else if (widget.value != oldWidget.value) {
      _progress.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) =>
      SlideTransition(position: _position, child: widget.child);
  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }
}

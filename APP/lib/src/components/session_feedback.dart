import 'package:flutter/material.dart';

/// One messenger per staff session. Flutter queues errors in order. At most
/// one success can wait behind them, and a newer error supersedes it.
class SessionFeedback {
  final key = GlobalKey<ScaffoldMessengerState>();
  int _errors = 0;
  SnackBar? _pending;
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _success;

  void success(SnackBar bar) {
    if (_errors > 0) {
      _pending = bar;
      return;
    }
    _replaceSuccess();
    final controller = _show(bar);
    _success = controller;
    controller?.closed.then((_) {
      if (identical(controller, _success)) _success = null;
    });
  }

  void error(SnackBar bar) {
    _pending = null;
    _replaceSuccess();
    final controller = _show(bar);
    if (controller == null) return;
    _errors++;
    controller.closed.then((_) {
      _errors--;
      if (_errors == 0 && _pending != null) {
        final next = _pending!;
        _pending = null;
        success(next);
      }
    });
  }

  void _replaceSuccess() {
    if (_success == null) return;
    _success = null;
    key.currentState?.removeCurrentSnackBar();
  }

  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _show(
    SnackBar bar,
  ) {
    final messenger = key.currentState;
    if (messenger == null) return null;
    return messenger.showSnackBar(
      bar,
      snackBarAnimationStyle: MediaQuery.disableAnimationsOf(messenger.context)
          ? AnimationStyle.noAnimation
          : null,
    );
  }
}

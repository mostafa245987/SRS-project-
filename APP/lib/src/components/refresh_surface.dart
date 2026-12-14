import '../styles/strings.dart';

import 'package:flutter/material.dart';

import '../styles/customer_home_appearance.dart';

/// Keeps the scrollable mounted even when a later read fails. Retrying this
/// banner repeats the read only, never the preceding mutation.
class RefreshSurface extends StatelessWidget {
  const RefreshSurface({
    super.key,
    required this.refreshing,
    required this.error,
    required this.onRetry,
    required this.child,
  });

  final bool refreshing;
  final String? error;
  final VoidCallback onRetry;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                child,
                PositionedDirectional(
                  top: 0,
                  start: 0,
                  end: 0,
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      duration: reduce
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      opacity: refreshing ? 1 : 0,
                      child: Semantics(
                        liveRegion: true,
                        label: refreshing ? context.tr('Refreshing') : null,
                        child: ColoredBox(
                          color: CustomerHomeAppearance.of(context)
                              .electricBlue,
                          child: SizedBox(height: 3),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (error != null)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .25,
              ),
              child: SingleChildScrollView(
                primary: false,
                child: Material(
                  color: CustomerHomeAppearance.of(context).amberBg,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 8, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              context.tr(
                                'Refresh failed. Showing last known data. $error',
                              ),
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: CustomerHomeAppearance.of(context)
                                        .amberFg,
                                  ),
                            ),
                          ),
                        ),
                        TextButton(
                          key: const Key('retry_refresh'),
                          onPressed: onRetry,
                          child: Text(context.tr('Retry')),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

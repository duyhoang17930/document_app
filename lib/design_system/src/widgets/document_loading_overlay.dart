import 'package:flutter/material.dart';

import '../theme/app_motion.dart';

/// Covers an editor while it opens, then fades away to reveal its ready view.
/// The document canvas itself is never animated or rebuilt by this widget.
class DocumentLoadingOverlay extends StatelessWidget {
  const DocumentLoadingOverlay({
    required this.loading,
    required this.backgroundColor,
    required this.child,
    super.key,
  });

  final bool loading;
  final Color backgroundColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = AppMotion.resolve(context, AppMotion.editorReveal);
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            ignoring: !loading,
            child: ExcludeSemantics(
              excluding: !loading,
              child: AnimatedOpacity(
                opacity: loading ? 1 : 0,
                duration: duration,
                curve: Curves.easeOutCubic,
                child: TickerMode(
                  enabled: loading,
                  child: ColoredBox(
                    color: backgroundColor,
                    child: const Center(child: CircularProgressIndicator()),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

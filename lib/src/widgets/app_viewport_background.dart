import 'package:flutter/material.dart';

/// Keeps the shared image behind the routed screens for the lifetime of the
/// MaterialApp. The image is decorative and never participates in hit testing.
class AppViewportBackground extends StatelessWidget {
  const AppViewportBackground({required this.child, super.key});

  static const assetPath = 'assets/images/app_background.png';
  static const darkAssetPath = 'assets/images/app_background_darkmode.png';

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: Image.asset(
                  isDark ? darkAssetPath : assetPath,
                  key: ValueKey(isDark ? darkAssetPath : assetPath),
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                  filterQuality: FilterQuality.medium,
                  gaplessPlayback: true,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

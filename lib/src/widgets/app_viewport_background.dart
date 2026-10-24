import 'package:flutter/material.dart';

/// Keeps the shared image behind the routed screens for the lifetime of the
/// MaterialApp. The image is decorative and never participates in hit testing.
class AppViewportBackground extends StatelessWidget {
  const AppViewportBackground({required this.child, super.key});

  static const assetPath = 'assets/images/app_background.png';

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Positioned.fill(
        child: RepaintBoundary(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: Image.asset(
                assetPath,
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
      if (Theme.of(context).brightness == Brightness.dark)
        const Positioned.fill(
          child: ColoredBox(color: Color.fromARGB(220, 12, 19, 31)),
        ),
      child,
    ],
  );
}

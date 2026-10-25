import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Motion for app-owned chrome. Native routes retain platform back gestures.
abstract final class AppMotion {
  static const press = Duration(milliseconds: 120);
  static const ribbon = Duration(milliseconds: 180);
  static const enter = Duration(milliseconds: 240);
  static const exit = Duration(milliseconds: 180);
  static const routeEnter = Duration(milliseconds: 260);
  static const routeExit = Duration(milliseconds: 200);
  static const editorEnter = Duration(milliseconds: 280);
  static const editorExit = Duration(milliseconds: 220);
  static const editorReveal = Duration(milliseconds: 140);
  static const curve = Cubic(.2, 0, 0, 1);

  static void selectionFeedback() => HapticFeedback.selectionClick();

  static Duration resolve(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ||
          MediaQuery.accessibleNavigationOf(context)
      ? Duration.zero
      : duration;

  static AnimationStyle sheet(BuildContext context) => AnimationStyle(
    duration: resolve(context, const Duration(milliseconds: 280)),
    reverseDuration: resolve(context, const Duration(milliseconds: 220)),
    curve: curve,
    reverseCurve: Curves.easeInCubic,
  );

  static AnimationStyle dialog(BuildContext context) => AnimationStyle(
    duration: resolve(context, const Duration(milliseconds: 220)),
    reverseDuration: resolve(context, const Duration(milliseconds: 160)),
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
}

/// Only wraps toolbar chrome; never wrap a document canvas with this widget.
class EditorChromeTransition extends StatelessWidget {
  const EditorChromeTransition({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      AppMotion.resolve(context, AppMotion.ribbon) == Duration.zero
      ? child
      : AnimatedSize(
          duration: AppMotion.resolve(context, AppMotion.ribbon),
          reverseDuration: AppMotion.resolve(context, AppMotion.ribbon),
          curve: AppMotion.curve,
          alignment: Alignment.topCenter,
          child: child,
        );
}

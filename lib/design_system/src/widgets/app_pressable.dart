import 'package:flutter/material.dart';

import '../theme/app_motion.dart';

/// A lightweight press state for custom app surfaces and navigation targets.
class AppPressable extends StatefulWidget {
  const AppPressable({
    required this.onTap,
    required this.child,
    this.borderRadius,
    this.splashFactory,
    this.splashColor,
    this.highlightColor,
    this.scale = .98,
    super.key,
  });

  final VoidCallback? onTap;
  final Widget child;
  final BorderRadius? borderRadius;
  final InteractiveInkFeatureFactory? splashFactory;
  final Color? splashColor;
  final Color? highlightColor;
  final double scale;

  @override
  State<AppPressable> createState() => _AppPressableState();
}

class _AppPressableState extends State<AppPressable> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final duration = AppMotion.resolve(context, AppMotion.press);
    return InkWell(
      onTap: widget.onTap,
      onHighlightChanged: _setPressed,
      borderRadius: widget.borderRadius,
      splashFactory: widget.splashFactory,
      splashColor: widget.splashColor,
      highlightColor: widget.highlightColor,
      child: AnimatedScale(
        scale: _pressed ? widget.scale : 1,
        duration: duration,
        curve: AppMotion.curve,
        child: widget.child,
      ),
    );
  }
}

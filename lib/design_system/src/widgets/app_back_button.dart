import 'package:flutter/material.dart';

import 'app_iconify.dart';

/// Back icon used by explicit controls and the app-wide [BackButton] theme.
class AppBackIcon extends StatelessWidget {
  const AppBackIcon({super.key, this.size = 26, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => AppIconifyMaterial(
    Icons.chevron_left,
    size: size,
    color:
        color ??
        IconTheme.of(context).color ??
        Theme.of(context).colorScheme.onSurface,
  );
}

/// A 48dp minimum-target back control with the Settings chevron appearance.
class AppBackButton extends StatelessWidget {
  const AppBackButton({
    required this.onPressed,
    super.key,
    this.tooltip,
    this.color,
    this.iconSize = 26,
  });

  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? color;
  final double iconSize;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onPressed,
    tooltip: tooltip ?? MaterialLocalizations.of(context).backButtonTooltip,
    constraints: const BoxConstraints.tightFor(width: 48, height: 48),
    padding: EdgeInsets.zero,
    icon: AppBackIcon(size: iconSize, color: color),
  );
}

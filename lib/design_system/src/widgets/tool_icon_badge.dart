import 'app_iconify.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class ToolIconBadge extends StatelessWidget {
  const ToolIconBadge({
    required this.icon,
    required this.color,
    this.size = 24,
    super.key,
  });
  final IconData icon;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color.withValues(alpha: .12),
      borderRadius: AppRadius.badge,
    ),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: AppIconifyMaterial(
        icon,
        size: size,
        color: Theme.of(context).brightness == Brightness.dark
            ? Color.lerp(color, Colors.white, .45)
            : color,
      ),
    ),
  );
}

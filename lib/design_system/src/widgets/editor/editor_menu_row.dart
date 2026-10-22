import '../app_iconify.dart';
import 'package:flutter/material.dart';

class EditorMenuRow extends StatelessWidget {
  const EditorMenuRow({
    required this.label,
    required this.icon,
    this.onTap,
    this.disabledReason,
    this.destructive = false,
    this.assetPath,
    super.key,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final String? disabledReason;
  final bool destructive;
  final String? assetPath;
  @override
  Widget build(BuildContext context) => ListTile(
    minTileHeight: 48,
    enabled: onTap != null,
    title: Text(label),
    subtitle: onTap == null && disabledReason != null
        ? Text(disabledReason!)
        : null,
    trailing: AppIconifyMaterial(
      icon,
      assetPath: assetPath,
      assetColor: destructive ? Theme.of(context).colorScheme.error : null,
    ),
    textColor: destructive ? Theme.of(context).colorScheme.error : null,
    iconColor: destructive ? Theme.of(context).colorScheme.error : null,
    onTap: onTap,
  );
}

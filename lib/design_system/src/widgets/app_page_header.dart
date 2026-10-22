import 'app_iconify.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/office_app_colors.dart';

class AppPageHeader extends StatelessWidget {
  const AppPageHeader({
    required this.title,
    this.subtitle,
    this.settingsLabel,
    this.onSettings,
    super.key,
  }) : assert(onSettings == null || settingsLabel != null);

  final String title;
  final String? subtitle;
  final String? settingsLabel;
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) => Padding(
    padding: AppLayout.pagePadding,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(subtitle!, style: Theme.of(context).textTheme.bodyLarge),
              ],
            ],
          ),
        ),
        if (onSettings != null)
          AppSettingsButton(label: settingsLabel!, onPressed: onSettings!),
      ],
    ),
  );
}

class AppSettingsButton extends StatelessWidget {
  const AppSettingsButton({
    required this.label,
    required this.onPressed,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    constraints: const BoxConstraints.tightFor(
      width: AppLayout.minHitTarget,
      height: AppLayout.minHitTarget,
    ),
    onPressed: onPressed,
    icon: const AppIconifyMaterial(Icons.settings_outlined),
  );
}

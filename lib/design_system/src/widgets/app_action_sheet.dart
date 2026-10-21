import 'app_iconify.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/office_app_colors.dart';
import '../state/ui_state.dart';

class AppActionSheet extends StatelessWidget {
  const AppActionSheet({
    required this.title,
    required this.actions,
    this.showHandle = true,
    super.key,
  });

  final String title;
  final List<AppSheetAction> actions;
  final bool showHandle;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      minimum: AppLayout.safeAreaMinimum,
      child: Padding(
        padding:
            const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.md,
              AppSpacing.md,
            ) +
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showHandle)
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(bottom: AppSpacing.md),
                    width: 32,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.outline,
                      borderRadius: AppRadius.button,
                    ),
                  ),
                ),
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.sm),
              for (final action in actions)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  minVerticalPadding: AppSpacing.sm,
                  enabled: action.state.canInvoke && action.onTap != null,
                  leading: action.state.status == UiActionStatus.busy
                      ? const SizedBox.square(
                          dimension: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : AppIconifyMaterial(
                          action.state.status == UiActionStatus.success
                              ? Icons.check_circle_outline
                              : action.icon,
                          color: action.color,
                        ),
                  title: Text(action.label),
                  subtitle: action.state.message == null
                      ? null
                      : Text(action.state.message!),
                  onTap: action.state.canInvoke ? action.onTap : null,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class AppSheetAction {
  const AppSheetAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
    this.state = const UiActionState(),
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;
  final UiActionState state;
}

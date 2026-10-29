import 'app_iconify.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/office_app_colors.dart';
import '../state/ui_state.dart';

class AppActionSheet extends StatelessWidget {
  const AppActionSheet({
    required this.title,
    required this.actions,
    this.header,
    this.showHandle = true,
    this.separateDestructiveActions = true,
    super.key,
  });

  final String title;
  final List<AppSheetAction> actions;
  final Widget? header;
  final bool showHandle;
  final bool separateDestructiveActions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final regularActions = separateDestructiveActions
        ? actions.where((action) => !action.destructive).toList()
        : actions;
    final destructiveActions = separateDestructiveActions
        ? actions.where((action) => action.destructive).toList()
        : const <AppSheetAction>[];
    return SafeArea(
      top: false,
      minimum: AppLayout.safeAreaMinimum,
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding:
              const EdgeInsets.fromLTRB(22, 6, 22, 10) +
              EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showHandle)
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 11),
                      width: 40,
                      height: 3,
                      decoration: BoxDecoration(
                        color: scheme.outlineVariant,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                header ??
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTypography.displayFamily,
                        fontFamilyFallback: AppTypography.fallbackFamilies,
                        color: scheme.onSurface,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                      ),
                    ),
                const SizedBox(height: 11),
                if (regularActions.isNotEmpty)
                  _AppSheetActionGroup(actions: regularActions),
                if (destructiveActions.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _AppSheetActionGroup(actions: destructiveActions),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AppSheetActionGroup extends StatelessWidget {
  const _AppSheetActionGroup({required this.actions});

  final List<AppSheetAction> actions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < actions.length; index++) ...[
            _AppSheetActionRow(action: actions[index]),
            if (index != actions.length - 1)
              Padding(
                padding: EdgeInsets.only(left: 58),
                child: Divider(
                  height: 1,
                  thickness: 1,
                  color: scheme.outlineVariant.withValues(alpha: .35),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _AppSheetActionRow extends StatelessWidget {
  const _AppSheetActionRow({required this.action});

  final AppSheetAction action;

  @override
  Widget build(BuildContext context) {
    final foreground = action.destructive
        ? const Color(0xFFE64A55)
        : action.color ?? Theme.of(context).colorScheme.onSurface;
    final enabled = action.state.canInvoke && action.onTap != null;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return InkWell(
      onTap: enabled ? action.onTap : null,
      child: SizedBox(
        height: action.state.message == null ? 52 : 62,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              SizedBox(
                width: 22,
                child: action.state.status == UiActionStatus.busy
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : AppIconifyMaterial(
                        action.state.status == UiActionStatus.success
                            ? Icons.check_circle_outline
                            : action.icon,
                        size: 20,
                        color: enabled ? foreground : muted,
                      ),
              ),
              const SizedBox(width: 17),
              Expanded(
                child: action.state.message == null
                    ? Text(
                        action.label,
                        style: TextStyle(
                          fontFamily: AppTypography.textFamily,
                          fontFamilyFallback: AppTypography.fallbackFamilies,
                          color: enabled ? foreground : muted,
                          fontSize: 15,
                          fontWeight: FontWeight.w400,
                          height: 1.2,
                        ),
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            action.label,
                            style: TextStyle(
                              fontFamily: AppTypography.textFamily,
                              fontFamilyFallback:
                                  AppTypography.fallbackFamilies,
                              color: enabled ? foreground : muted,
                              fontSize: 14,
                              fontWeight: FontWeight.w400,
                              height: 1.15,
                            ),
                          ),
                          Text(
                            action.state.message!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppTypography.textFamily,
                              fontFamilyFallback:
                                  AppTypography.fallbackFamilies,
                              color: muted,
                              fontSize: 10,
                              fontWeight: FontWeight.w400,
                              height: 1.15,
                            ),
                          ),
                        ],
                      ),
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
    this.destructive = false,
    this.state = const UiActionState(),
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;
  final bool destructive;
  final UiActionState state;
}

class AppSelectionSheet<T> extends StatelessWidget {
  const AppSelectionSheet({
    required this.title,
    required this.choices,
    required this.selected,
    super.key,
  });

  final String title;
  final List<(T, String)> choices;
  final T selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      minimum: AppLayout.safeAreaMinimum,
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 6, 22, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.only(bottom: 11),
                  width: 40,
                  height: 3,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppTypography.displayFamily,
                  fontFamilyFallback: AppTypography.fallbackFamilies,
                  color: scheme.onSurface,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 11),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var index = 0; index < choices.length; index++) ...[
                      _AppSelectionRow<T>(
                        choice: choices[index],
                        selected: choices[index].$1 == selected,
                      ),
                      if (index != choices.length - 1)
                        Padding(
                          padding: EdgeInsets.only(left: 52),
                          child: Divider(
                            height: 1,
                            thickness: 1,
                            color: scheme.outlineVariant.withValues(alpha: .35),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppSelectionRow<T> extends StatelessWidget {
  const _AppSelectionRow({required this.choice, required this.selected});

  final (T, String) choice;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => Navigator.pop(context, choice.$1),
      child: SizedBox(
        height: 52,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  choice.$2,
                  style: TextStyle(
                    fontFamily: AppTypography.textFamily,
                    fontFamilyFallback: AppTypography.fallbackFamilies,
                    color: scheme.onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w400,
                    height: 1.2,
                  ),
                ),
              ),
              if (selected)
                const AppIconifyMaterial(
                  Icons.check,
                  size: 20,
                  color: Color(0xFF2588F8),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

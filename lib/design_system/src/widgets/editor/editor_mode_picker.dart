import '../app_iconify.dart';
import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_motion.dart';

class EditorModePicker<T> extends StatelessWidget {
  const EditorModePicker({
    required this.value,
    required this.values,
    required this.label,
    required this.tooltip,
    required this.onChanged,
    super.key,
  });
  final T value;
  final List<T> values;
  final String Function(T) label;
  final String tooltip;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      borderRadius: AppRadius.pill,
      clipBehavior: Clip.antiAlias,
      child: PopupMenuButton<T>(
        popUpAnimationStyle: AppMotion.sheet(context),
        enabled: onChanged != null,
        tooltip: tooltip,
        initialValue: value,
        onSelected: onChanged,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.menu),
        itemBuilder: (_) => [
          for (final item in values)
            PopupMenuItem(
              value: item,
              height: 48,
              child: Row(
                children: [
                  Expanded(child: Text(label(item))),
                  if (item == value)
                    const AppIconifyMaterial(Icons.check_rounded),
                ],
              ),
            ),
        ],
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    label(value),
                    style: EditorTypography.control.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                AppIconifyMaterial(
                  Icons.unfold_more_rounded,
                  size: 20,
                  color: colors.onSurface,
                  assetPath:
                      'assets/icons/word_editor/toolbar/topbar-dropdown-chevron.svg',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

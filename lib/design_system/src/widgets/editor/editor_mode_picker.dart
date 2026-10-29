import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_motion.dart';
import '../app_iconify.dart';

class EditorModePicker<T> extends StatelessWidget {
  const EditorModePicker({
    required this.value,
    required this.values,
    required this.label,
    required this.tooltip,
    required this.sheetTitle,
    required this.onChanged,
    this.compact = false,
    this.dropdownAssetPath,
    this.iconAssetFor,
    super.key,
  });
  final T value;
  final List<T> values;
  final String Function(T) label;
  final String tooltip;
  final String sheetTitle;
  final ValueChanged<T>? onChanged;
  final bool compact;
  final String? dropdownAssetPath;
  final String? Function(T)? iconAssetFor;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.center,
      child: Material(
        color: colors.surface,
        borderRadius: AppRadius.pill,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onChanged == null
              ? null
              : () async {
                  final selected = await showModalBottomSheet<T>(
                    context: context,
                    isScrollControlled: true,
                    showDragHandle: true,
                    backgroundColor: colors.surfaceContainerLow,
                    barrierColor: Colors.black.withValues(alpha: .32),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(30),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    sheetAnimationStyle: AppMotion.sheet(context),
                    builder: (sheetContext) => SafeArea(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight:
                              MediaQuery.sizeOf(sheetContext).height * .85,
                        ),
                        child: SingleChildScrollView(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 22),
                                  child: Text(
                                    sheetTitle,
                                    style: Theme.of(sheetContext)
                                        .textTheme
                                        .titleLarge
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                Material(
                                  color: colors.surface,
                                  borderRadius: BorderRadius.circular(24),
                                  clipBehavior: Clip.antiAlias,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      for (
                                        var index = 0;
                                        index < values.length;
                                        index++
                                      ) ...[
                                        if (index > 0)
                                          Divider(
                                            height: 1,
                                            thickness: 1,
                                            indent: 24,
                                            endIndent: 24,
                                            color: colors.outlineVariant
                                                .withValues(alpha: .35),
                                          ),
                                        ListTile(
                                          minVerticalPadding: 12,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 24,
                                              ),
                                          leading: _modeLeading(
                                            sheetContext,
                                            values[index],
                                          ),
                                          title: Text(
                                            label(values[index]),
                                            style: Theme.of(
                                              sheetContext,
                                            ).textTheme.titleMedium,
                                          ),
                                          trailing: values[index] == value
                                              ? Icon(
                                                  Icons.check_rounded,
                                                  color: colors.primary,
                                                  size: 28,
                                                )
                                              : const SizedBox(width: 28),
                                          onTap: () => Navigator.pop(
                                            sheetContext,
                                            values[index],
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
                      ),
                    ),
                  );
                  if (selected != null) onChanged!(selected);
                },
          borderRadius: AppRadius.pill,
          child: Semantics(
            button: true,
            label: tooltip,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: compact ? 32 : 48),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 13 : 12,
                  vertical: compact ? 6 : 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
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
                      size: EditorGeometry.icon,
                      color: colors.onSurface,
                      assetPath: dropdownAssetPath,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _modeLeading(BuildContext context, T mode) {
    final icon = _modeIcon(mode);
    final assetPath = iconAssetFor?.call(mode);
    if (assetPath == null) {
      return Icon(
        icon,
        size: 26,
        color: Theme.of(context).colorScheme.onSurface,
      );
    }
    return AppIconifyMaterial(
      icon,
      assetPath: assetPath,
      size: 26,
      assetColor: Theme.of(context).colorScheme.onSurface,
    );
  }
}

IconData _modeIcon<T>(T mode) =>
    switch (mode.toString().split('.').last.toLowerCase()) {
      'edit' => Icons.edit_outlined,
      'insert' => Icons.add_box_outlined,
      'format' => Icons.tune_rounded,
      'formula' => Icons.functions_rounded,
      _ => Icons.build_outlined,
    };

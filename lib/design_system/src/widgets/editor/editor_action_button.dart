import '../app_iconify.dart';
import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_motion.dart';
import '../../theme/office_app_colors.dart';
import 'editor_toolbar_metrics.dart';

@immutable
class EditorActionView {
  const EditorActionView({
    required this.id,
    required this.label,
    required this.icon,
    this.onPressed,
    this.disabledReason,
    this.selected = false,
    this.mixed = false,
    this.value,
    this.group = 'edit',
    this.assetPath,
    this.customIcon,
    this.labelStyle,
    this.themeAssetForeground = false,
  });
  final String id, label, group;
  final IconData icon;
  final VoidCallback? onPressed;
  final String? disabledReason, value;
  final bool selected, mixed;
  final String? assetPath;
  final Widget? customIcon;
  final TextStyle? labelStyle;
  final bool themeAssetForeground;
}

class EditorActionButton extends StatelessWidget {
  const EditorActionButton({
    required this.action,
    this.iconOnly = false,
    this.dense = false,
    this.compact = false,
    this.iconSize,
    super.key,
  });
  final EditorActionView action;
  final bool iconOnly;
  final bool dense;
  final bool compact;
  final double? iconSize;
  @override
  Widget build(BuildContext context) {
    final colors = OfficeAppColors.of(context);
    final selected = action.selected || action.mixed;
    final foreground = selected
        ? colors.onEditorSelection
        : colors.onEditorChrome;
    final label = [
      action.label,
      if (action.value != null) action.value!,
    ].join(': ');
    const renderedIconSize = EditorToolbarMetrics.iconSize;
    final icon = AppIconifyMaterial(
      action.mixed ? Icons.remove_rounded : action.icon,
      size: action.assetPath != null
          ? renderedIconSize * 1.5
          : renderedIconSize,
      color: action.onPressed == null
          ? Theme.of(context).disabledColor
          : foreground,
      assetPath: action.assetPath,
      assetForegroundColor: action.themeAssetForeground ? foreground : null,
      // Keep the supplied SVG palette when an action is selected. Tinting
      // with srcIn would flatten multi-tone artwork into one solid color.
      assetColor: action.onPressed == null
          ? Theme.of(context).disabledColor
          : null,
    );
    final iconWidget = action.assetPath != null
        ? SizedBox.square(
            dimension: renderedIconSize,
            child: OverflowBox(
              minWidth: 0,
              minHeight: 0,
              maxWidth: renderedIconSize * 1.5,
              maxHeight: renderedIconSize * 1.5,
              child: icon,
            ),
          )
        : icon;
    return Semantics(
      button: true,
      enabled: action.onPressed != null,
      selected: selected,
      label: label,
      value: action.mixed ? '—' : action.value,
      child: Tooltip(
        message: action.onPressed == null && action.disabledReason != null
            ? '$label: ${action.disabledReason}'
            : label,
        child: Material(
          animationDuration: AppMotion.resolve(context, AppMotion.press),
          color: selected ? colors.editorSelection : Colors.transparent,
          borderRadius: AppRadius.action,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('editor-action-${action.id}'),
            onTap: action.onPressed,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: compact ? 44 : 48,
                minHeight: iconOnly ? 32 : 48,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: ExcludeSemantics(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Opacity(
                        opacity: action.onPressed == null ? .4 : 1,
                        child: SizedBox.square(
                          dimension: renderedIconSize,
                          child: FittedBox(
                            fit: BoxFit.contain,
                            child: action.customIcon ?? iconWidget,
                          ),
                        ),
                      ),
                      if (!iconOnly) ...[
                        const SizedBox(height: 2),
                        if (dense)
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style:
                                  (action.labelStyle ??
                                          EditorTypography.control)
                                      .copyWith(
                                        fontSize: 12,
                                        height: 1.2,
                                        color: action.onPressed == null
                                            ? Theme.of(context).disabledColor
                                            : foreground,
                                      ),
                            ),
                          )
                        else
                          Text(
                            label,
                            maxLines: compact ? 1 : null,
                            softWrap: !compact,
                            overflow: compact ? TextOverflow.ellipsis : null,
                            textAlign: TextAlign.center,
                            style:
                                (action.labelStyle ?? EditorTypography.control)
                                    .copyWith(
                                      fontSize: 12,
                                      height: 1.2,
                                      color: action.onPressed == null
                                          ? Theme.of(context).disabledColor
                                          : foreground,
                                    ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

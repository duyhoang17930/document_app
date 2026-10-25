import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Shared app dialog surface and layout for confirmation, input, and picker UI.
///
/// Content is height constrained and scrollable so dialogs remain usable on
/// small screens and with the system's larger text settings.
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    this.icon,
    this.iconPadding,
    this.iconColor,
    this.title,
    this.titlePadding,
    this.titleTextStyle,
    this.content,
    this.contentPadding,
    this.contentTextStyle,
    this.actions,
    this.actionsPadding,
    this.actionsAlignment,
    this.actionsOverflowButtonSpacing,
    this.actionsOverflowDirection,
    this.actionsOverflowAlignment,
    this.buttonPadding,
    this.backgroundColor,
    this.elevation,
    this.semanticLabel,
    this.insetPadding,
    this.clipBehavior = Clip.none,
    this.shape,
    this.alignment,
    this.constraints,
    this.scrollable = false,
    this.surfaceTintColor,
  });

  final Widget? icon;
  final EdgeInsetsGeometry? iconPadding;
  final Color? iconColor;
  final Widget? title;
  final EdgeInsetsGeometry? titlePadding;
  final TextStyle? titleTextStyle;
  final Widget? content;
  final EdgeInsetsGeometry? contentPadding;
  final TextStyle? contentTextStyle;
  final List<Widget>? actions;
  final EdgeInsetsGeometry? actionsPadding;
  final MainAxisAlignment? actionsAlignment;
  final double? actionsOverflowButtonSpacing;
  final VerticalDirection? actionsOverflowDirection;
  final OverflowBarAlignment? actionsOverflowAlignment;
  final EdgeInsetsGeometry? buttonPadding;
  final Color? backgroundColor;
  final double? elevation;
  final String? semanticLabel;
  final EdgeInsets? insetPadding;
  final Clip clipBehavior;
  final ShapeBorder? shape;
  final AlignmentGeometry? alignment;
  final BoxConstraints? constraints;
  final bool scrollable;
  final Color? surfaceTintColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dialogTheme = theme.dialogTheme;
    final maxHeight = MediaQuery.sizeOf(context).height * .82;
    final resolvedTitlePadding =
        titlePadding ?? const EdgeInsets.fromLTRB(24, 24, 24, 0);
    final resolvedContentPadding =
        contentPadding ?? const EdgeInsets.fromLTRB(24, 16, 24, 0);
    final resolvedActionsPadding =
        actionsPadding ?? const EdgeInsets.fromLTRB(24, 16, 24, 16);
    final resolvedActions = actions;

    final topChildren = <Widget>[];
    if (icon != null) {
      topChildren.add(
        Padding(
          padding: iconPadding ?? const EdgeInsets.only(top: 24),
          child: IconTheme(
            data: IconThemeData(color: iconColor),
            child: icon!,
          ),
        ),
      );
    }
    if (title != null) {
      topChildren.add(
        Padding(
          padding: resolvedTitlePadding,
          child: DefaultTextStyle(
            style:
                titleTextStyle ??
                dialogTheme.titleTextStyle ??
                theme.textTheme.titleLarge!,
            child: title!,
          ),
        ),
      );
    }
    final dialogChildren = <Widget>[...topChildren];
    if (content != null) {
      dialogChildren.add(
        Flexible(
          fit: FlexFit.loose,
          child: SingleChildScrollView(
            padding: resolvedContentPadding,
            child: DefaultTextStyle(
              style:
                  contentTextStyle ??
                  dialogTheme.contentTextStyle ??
                  theme.textTheme.bodyMedium!,
              child: content!,
            ),
          ),
        ),
      );
    }
    if (resolvedActions != null && resolvedActions.isNotEmpty) {
      dialogChildren.add(
        Padding(
          padding: resolvedActionsPadding,
          child: OverflowBar(
            alignment: actionsAlignment ?? MainAxisAlignment.end,
            spacing: actionsOverflowButtonSpacing ?? 8,
            overflowDirection:
                actionsOverflowDirection ?? VerticalDirection.down,
            overflowAlignment:
                actionsOverflowAlignment ?? OverflowBarAlignment.end,
            children: [
              for (final action in resolvedActions)
                Padding(
                  padding: buttonPadding ?? EdgeInsets.zero,
                  child: action,
                ),
            ],
          ),
        ),
      );
    }

    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      label: semanticLabel,
      child: Dialog(
        backgroundColor:
            backgroundColor ?? dialogTheme.backgroundColor ?? scheme.surface,
        surfaceTintColor: surfaceTintColor ?? Colors.transparent,
        elevation: elevation ?? dialogTheme.elevation ?? 0,
        insetPadding:
            insetPadding ??
            const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        clipBehavior: clipBehavior == Clip.none ? Clip.antiAlias : clipBehavior,
        shape:
            shape ??
            dialogTheme.shape ??
            const RoundedRectangleBorder(borderRadius: AppRadius.card),
        alignment: alignment,
        child: ConstrainedBox(
          constraints: (constraints ?? const BoxConstraints(maxWidth: 480))
              .copyWith(maxHeight: maxHeight),
          child: Theme(
            data: theme.copyWith(
              filledButtonTheme: FilledButtonThemeData(
                style:
                    (theme.filledButtonTheme.style ??
                            FilledButton.styleFrom(
                              shape: const RoundedRectangleBorder(
                                borderRadius: AppRadius.button,
                              ),
                            ))
                        .copyWith(
                          backgroundColor: WidgetStateProperty.resolveWith((
                            states,
                          ) {
                            if (states.contains(WidgetState.disabled)) {
                              return scheme.surfaceContainerHighest;
                            }
                            return AppTheme.actionBlue;
                          }),
                          foregroundColor: WidgetStateProperty.resolveWith((
                            states,
                          ) {
                            return states.contains(WidgetState.disabled)
                                ? scheme.onSurfaceVariant
                                : Colors.white;
                          }),
                        ),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: dialogChildren,
            ),
          ),
        ),
      ),
    );
  }
}

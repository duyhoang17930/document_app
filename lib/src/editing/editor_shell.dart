import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart';
import '../l10n/app_localizations.dart';
import 'editor_action.dart';

class EditorHeader extends StatelessWidget implements PreferredSizeWidget {
  const EditorHeader({
    required this.kind,
    required this.mode,
    required this.modes,
    required this.onMode,
    required this.onBack,
    required this.onSave,
    required this.onUndo,
    required this.onRedo,
    required this.onShare,
    required this.onMenu,
    required this.dirty,
    required this.busy,
    required this.compact,
    this.documentName = '',
    this.textScale = 1,
    this.toolbarAssetRoot,
    super.key,
  });
  final EditorKind kind;
  final EditorMode mode;
  final List<EditorMode> modes;
  final ValueChanged<EditorMode> onMode;
  final VoidCallback onBack, onMenu;
  final VoidCallback? onSave, onUndo, onRedo, onShare;
  final bool dirty, busy, compact;
  final String documentName;
  final double textScale;
  final String? toolbarAssetRoot;
  @override
  Size get preferredSize =>
      Size.fromHeight(EditorChromeHeader.height(textScale));
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return EditorChromeHeader(
      family: _family(kind),
      documentName: documentName,
      textScale: textScale,
      toolbarAssetRoot: toolbarAssetRoot,
      status: dirty ? l.unsavedChanges : l.savedLocally,
      busy: busy,
      doneLabel: l.done,
      undoLabel: l.editorUndo,
      redoLabel: l.editorRedo,
      moreLabel: l.more,
      viewLabel: l.editorZoomIn,
      onDone: onBack,
      onUndo: onUndo,
      onRedo: onRedo,
      onMore: onMenu,
      modePicker: EditorModePicker<EditorMode>(
        value: mode,
        values: modes,
        label: (value) => value.label(l),
        tooltip: mode.label(l),
        sheetTitle: l.tools,
        onChanged: busy ? null : onMode,
        dropdownAssetPath: toolbarAssetRoot == null
            ? null
            : '$toolbarAssetRoot/topbar-dropdown-chevron.svg',
      ),
    );
  }
}

DocumentSemanticColor _family(EditorKind kind) => switch (kind) {
  EditorKind.sheet => DocumentSemanticColor.sheet,
  EditorKind.slide => DocumentSemanticColor.slide,
  EditorKind.pdf => DocumentSemanticColor.pdf,
};

class EditorRibbon extends StatelessWidget {
  const EditorRibbon({
    required this.kind,
    required this.mode,
    required this.isEnabled,
    required this.onAction,
    this.disabledReason,
    this.isSelected,
    this.isMixed,
    this.value,
    this.assetPathFor,
    this.twoRows,
    this.compact = false,
    this.minHeight,
    this.iconSize,
    super.key,
  });
  final EditorKind kind;
  final EditorMode mode;
  final bool Function(EditorAction) isEnabled;
  final bool Function(EditorAction)? isSelected, isMixed;
  final String? Function(EditorAction)? value;
  final String? Function(EditorAction)? assetPathFor;
  final ValueChanged<EditorAction> onAction;
  final String? Function(EditorAction)? disabledReason;
  final bool? twoRows;
  final bool compact;
  final double? minHeight;
  final double? iconSize;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return EditorChromeTransition(
      child: EditorChromeRibbon(
        twoRows: twoRows ?? (mode == EditorMode.edit && kind != EditorKind.pdf),
        compact: compact,
        minHeight: minHeight,
        iconSize: iconSize,
        actions: [
          for (final action in editorActions(kind, mode))
            EditorActionView(
              id: action.name,
              label: kind == EditorKind.pdf && action == EditorAction.previous
                  ? (mode == EditorMode.compose
                        ? l.pdfMovePageEarlier
                        : l.pdfPreviousMatch)
                  : kind == EditorKind.pdf && action == EditorAction.next
                  ? (mode == EditorMode.compose
                        ? l.pdfMovePageLater
                        : l.pdfNextMatch)
                  : action.label(l),
              icon: action.icon,
              group: action.group,
              selected: isSelected?.call(action) ?? false,
              mixed: isMixed?.call(action) ?? false,
              value: value?.call(action),
              customIcon: kind == EditorKind.pdf && action == EditorAction.color
                  ? Icon(
                      Icons.circle,
                      color: Color(
                        0xff000000 |
                            (int.tryParse(
                                  (value?.call(action) ?? '#D02020')
                                      .replaceFirst('#', ''),
                                  radix: 16,
                                ) ??
                                0xd02020),
                      ),
                      size: iconSize ?? 24,
                    )
                  : null,
              assetPath: assetPathFor?.call(action),
              themeAssetForeground: kind == EditorKind.pdf,
              disabledReason:
                  disabledReason?.call(action) ?? l.unsupportedMessage,
              onPressed: isEnabled(action) ? () => onAction(action) : null,
            ),
        ],
      ),
    );
  }
}

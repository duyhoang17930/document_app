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
    super.key,
  });
  final EditorKind kind;
  final EditorMode mode;
  final List<EditorMode> modes;
  final ValueChanged<EditorMode> onMode;
  final VoidCallback onBack;
  final VoidCallback? onSave, onUndo, onRedo, onShare;
  final VoidCallback onMenu;
  final bool dirty, busy, compact;
  @override
  Size get preferredSize => Size.fromHeight(compact ? 112 : 64);
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final family = switch (kind) {
      EditorKind.sheet => DocumentSemanticColor.sheet,
      EditorKind.slide => DocumentSemanticColor.slide,
      EditorKind.pdf => DocumentSemanticColor.pdf,
    };
    final color = family.editorHeader(Theme.of(context).colorScheme);
    final controls = [
      IconButton(
        tooltip: l.save,
        onPressed: busy ? null : onSave,
        icon: busy
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.check),
      ),
      IconButton(
        tooltip: l.editorUndo,
        onPressed: busy ? null : onUndo,
        icon: const Icon(Icons.undo),
      ),
      IconButton(
        tooltip: l.editorRedo,
        onPressed: busy ? null : onRedo,
        icon: const Icon(Icons.redo),
      ),
      IconButton(
        tooltip: l.shareTool,
        onPressed: busy ? null : onShare,
        icon: const Icon(Icons.ios_share),
      ),
    ];
    return Material(
      color: color,
      child: SafeArea(
        bottom: false,
        child: IconButtonTheme(
          data: IconButtonThemeData(
            style: IconButton.styleFrom(
              foregroundColor: family.onEditorHeader,
              disabledForegroundColor: family.onEditorHeader.withValues(
                alpha: .4,
              ),
              minimumSize: const Size(48, 48),
            ),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 64,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: l.close,
                      onPressed: busy ? null : onBack,
                      icon: const Icon(Icons.arrow_back),
                    ),
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<EditorMode>(
                            value: mode,
                            isExpanded: true,
                            items: [
                              for (final value in modes)
                                DropdownMenuItem(
                                  value: value,
                                  child: Text(
                                    value.label(l),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: busy
                                ? null
                                : (v) {
                                    if (v != null) onMode(v);
                                  },
                          ),
                        ),
                      ),
                    ),
                    if (!compact) ...controls,
                    IconButton(
                      tooltip: l.more,
                      onPressed: busy ? null : onMenu,
                      icon: const Icon(Icons.more_horiz),
                    ),
                  ],
                ),
              ),
              if (compact)
                SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(left: 16),
                          child: Text(
                            dirty ? l.unsavedChanges : l.savedLocally,
                            style: TextStyle(color: family.onEditorHeader),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      ...controls,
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

class EditorRibbon extends StatelessWidget {
  const EditorRibbon({
    required this.kind,
    required this.mode,
    required this.isEnabled,
    required this.onAction,
    this.disabledReason,
    super.key,
  });
  final EditorKind kind;
  final EditorMode mode;
  final bool Function(EditorAction) isEnabled;
  final ValueChanged<EditorAction> onAction;
  final String? Function(EditorAction)? disabledReason;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final action in editorActions(kind, mode))
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Tooltip(
                  message: isEnabled(action)
                      ? action.label(l)
                      : '${action.label(l)}: ${disabledReason?.call(action) ?? l.unsupportedMessage}',
                  child: TextButton.icon(
                    onPressed: isEnabled(action)
                        ? () => onAction(action)
                        : null,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    icon: Icon(action.icon, size: 20),
                    label: Text(action.label(l)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

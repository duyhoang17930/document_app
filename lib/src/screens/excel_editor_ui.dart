import 'package:flutter/material.dart';

import 'package:document_app/design_system/design_system.dart';
import '../editing/editor_action.dart';
import '../l10n/app_localizations.dart';
import 'excel_editor_assets.dart';
import '../l10n/word_localizations.dart';
import 'word_ui_tokens.dart';

class ExcelEditorAppBar extends StatelessWidget implements PreferredSizeWidget {
  const ExcelEditorAppBar({
    super.key,
    required this.accent,
    required this.mode,
    required this.modes,
    required this.busy,
    required this.previewMode,
    required this.canUndo,
    required this.canRedo,
    required this.onBack,
    required this.onDone,
    required this.onUndo,
    required this.onRedo,
    required this.onMode,
    required this.onSheets,
    required this.onShare,
    required this.onMore,
  });

  final Color accent;
  final EditorMode mode;
  final List<EditorMode> modes;
  final bool busy, previewMode, canUndo, canRedo;
  final VoidCallback onBack, onDone, onSheets, onShare, onMore;
  final VoidCallback? onUndo, onRedo;
  final ValueChanged<EditorMode> onMode;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    Widget assetButton(String label, String asset, VoidCallback? onPressed) {
      final fallbackIcon = switch (asset) {
        'topbar-check' => Icons.check_rounded,
        'topbar-undo' => Icons.undo_rounded,
        'topbar-redo' => Icons.redo_rounded,
        'topbar-sync' => Icons.sync_rounded,
        _ => Icons.more_horiz_rounded,
      };
      return IconButton(
        tooltip: label,
        onPressed: busy ? null : onPressed,
        style: IconButton.styleFrom(
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        constraints: const BoxConstraints(minWidth: 34, minHeight: 44),
        padding: const EdgeInsets.all(6),
        icon: AppIconifyMaterial(
          fallbackIcon,
          assetPath: ExcelEditorAssets.toolbar(asset),
          assetColor: onPressed == null ? Colors.white54 : Colors.white,
          size: 20,
        ),
      );
    }

    return AppBar(
      toolbarHeight: kToolbarHeight,
      backgroundColor: accent,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 0,
      leadingWidth: previewMode ? 48 : 126,
      leading: previewMode
          ? IconButton(
              tooltip: l.wordBack,
              onPressed: busy ? null : onBack,
              icon: const Icon(Icons.arrow_back_rounded),
            )
          : Row(
              children: [
                SizedBox(
                  width: 38,
                  child: assetButton(l.done, 'topbar-check', onDone),
                ),
                SizedBox(
                  width: 42,
                  child: assetButton(l.editorUndo, 'topbar-undo', onUndo),
                ),
                SizedBox(
                  width: 42,
                  child: assetButton(l.editorRedo, 'topbar-redo', onRedo),
                ),
              ],
            ),
      title: previewMode
          ? Text(WordLocalizations.of(context).wordPreview)
          : _ExcelModeSelector(
              value: mode,
              values: modes,
              enabled: !busy,
              onChanged: onMode,
            ),
      actions: [
        if (previewMode)
          IconButton(
            tooltip: l.shareTool,
            onPressed: busy ? null : onShare,
            icon: AppIconifyMaterial(
              Icons.ios_share_rounded,
              assetPath: ExcelEditorAssets.menu('menu-share'),
              assetColor: Colors.white,
              size: 20,
            ),
          )
        else
          assetButton(
            WordLocalizations.of(context).wordPageNavigation,
            'topbar-sync',
            onSheets,
          ),
        IconButton(
          tooltip: l.more,
          onPressed: busy ? null : onMore,
          icon: AppIconifyMaterial(
            Icons.more_horiz_rounded,
            assetPath: ExcelEditorAssets.toolbar('topbar-more-horizontal'),
            assetColor: Colors.white,
            size: 20,
          ),
        ),
      ],
    );
  }
}

class _ExcelModeSelector extends StatelessWidget {
  const _ExcelModeSelector({
    required this.value,
    required this.values,
    required this.enabled,
    required this.onChanged,
  });

  final EditorMode value;
  final List<EditorMode> values;
  final bool enabled;
  final ValueChanged<EditorMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return PopupMenuButton<EditorMode>(
      enabled: enabled,
      tooltip: l.select,
      onSelected: onChanged,
      color: Colors.white,
      itemBuilder: (context) => [
        for (final mode in values)
          PopupMenuItem(value: mode, child: Text(mode.label(l))),
      ],
      child: Container(
        constraints: const BoxConstraints(minHeight: 32),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                value.label(l),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF202124),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 5),
            AppIconifyMaterial(
              Icons.expand_more_rounded,
              assetPath: ExcelEditorAssets.toolbar('topbar-dropdown-chevron'),
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              size: 14,
            ),
          ],
        ),
      ),
    );
  }
}

class ExcelActionBar extends StatelessWidget {
  const ExcelActionBar({
    super.key,
    required this.accent,
    required this.previewMode,
    required this.enabled,
    required this.onPreview,
    required this.onEdit,
    required this.onFullscreen,
    required this.onPrint,
  });

  final Color accent;
  final bool previewMode, enabled;
  final VoidCallback onPreview, onEdit, onFullscreen, onPrint;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final labels = WordLocalizations.of(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    Widget actionIcon((String, IconData, VoidCallback, bool, String?) entry) {
      final iconColor = !enabled
          ? Colors.grey
          : entry.$4
          ? accent
          : onSurface.withValues(alpha: .8);
      if (entry.$5 == null) {
        return Icon(entry.$2, size: 19, color: iconColor);
      }
      return AppIconifyMaterial(
        entry.$2,
        assetPath: entry.$5,
        assetColor: iconColor,
        size: 19,
      );
    }

    final entries = [
      (
        labels.wordPreview,
        Icons.description_outlined,
        onPreview,
        previewMode,
        null,
      ),
      (labels.wordEditLabel, Icons.edit_outlined, onEdit, !previewMode, null),
      (
        labels.wordFullScreen,
        Icons.fullscreen_rounded,
        onFullscreen,
        false,
        null,
      ),
      (
        l.printTool,
        Icons.print_outlined,
        onPrint,
        false,
        ExcelEditorAssets.menu('menu-print'),
      ),
    ];
    return Container(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .045),
            blurRadius: 18,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: Material(
        color: WordUi.surface(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.only(top: 1, bottom: 3),
            child: Row(
              children: [
                for (final entry in entries)
                  Expanded(
                    child: InkWell(
                      onTap: enabled ? entry.$3 : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 6,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            actionIcon(entry),
                            const SizedBox(height: 4),
                            Text(
                              entry.$1,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: !enabled
                                    ? Colors.grey
                                    : entry.$4
                                    ? accent
                                    : onSurface.withValues(alpha: .8),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ExcelMoreMenu {
  const ExcelMoreMenu._();

  static Future<String?> show(
    BuildContext context, {
    required bool canSave,
    required bool canShare,
  }) {
    final word = wordStrings(context);
    final wordLabels = WordLocalizations.of(context);
    final entries = <(String, String, String, bool, bool)>[
      (word.wordSave, 'menu-save', 'save', canSave, false),
      (word.wordSaveAs, 'menu-save-as', 'saveAs', canSave, false),
      (wordLabels.wordConvertToPdf, 'menu-export-pdf', 'convert', true, false),
      (wordLabels.wordGoToPageTitle, 'menu-go-to-page', 'page', true, false),
      (word.wordPrint, 'menu-print', 'print', true, false),
      (word.wordShare, 'menu-share', 'share', canShare, false),
      (wordLabels.wordFileInfo, 'menu-file-info', 'info', true, false),
      (word.wordDelete, 'menu-delete', 'delete', true, true),
    ];
    return showGeneralDialog<String>(
      context: context,
      requestFocus: false,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black.withValues(alpha: .03),
      transitionDuration: WordUi.motion(context),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        final top =
            MediaQuery.of(dialogContext).padding.top + kToolbarHeight + 2;
        return Stack(
          children: [
            Positioned(
              top: top,
              right: 14,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  width: (MediaQuery.sizeOf(dialogContext).width * .53).clamp(
                    208.0,
                    300.0,
                  ),
                  constraints: BoxConstraints(
                    maxHeight:
                        (MediaQuery.sizeOf(dialogContext).height -
                                MediaQuery.viewInsetsOf(dialogContext).bottom -
                                MediaQuery.paddingOf(dialogContext).top -
                                kToolbarHeight -
                                16)
                            .clamp(0.0, 560.0),
                  ),
                  decoration: BoxDecoration(
                    color:
                        Theme.of(dialogContext).brightness == Brightness.light
                        ? Colors.white.withValues(alpha: .94)
                        : WordUi.surface(dialogContext),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .10),
                        blurRadius: 24,
                        spreadRadius: 1,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: entries.length,
                    separatorBuilder: (context, index) => const Divider(
                      height: 1,
                      thickness: .5,
                      color: Color(0xFFD8D8DD),
                    ),
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      final color = entry.$5
                          ? const Color(0xFFFF453A)
                          : entry.$4
                          ? Theme.of(context).colorScheme.onSurface
                          : Colors.grey;
                      return InkWell(
                        onTap: entry.$4
                            ? () => Navigator.pop(dialogContext, entry.$3)
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    entry.$1,
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontFamily: 'SFProText',
                                      fontSize: 15,
                                      letterSpacing: 0,
                                      fontWeight: FontWeight.w400,
                                      color: color,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              AppIconifyMaterial(
                                Icons.more_horiz_rounded,
                                assetPath: ExcelEditorAssets.menu(entry.$2),
                                assetColor: color,
                                size: 19,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

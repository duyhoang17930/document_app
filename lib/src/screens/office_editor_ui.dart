import 'package:flutter/material.dart';

import 'package:document_app/design_system/design_system.dart';
import '../editing/editor_action.dart';
import '../l10n/app_localizations.dart';
import '../l10n/word_localizations.dart';
import 'word_ui_tokens.dart';

class OfficeEditorAppBar extends StatelessWidget
    implements PreferredSizeWidget {
  const OfficeEditorAppBar({
    super.key,
    this.assetRoot = 'assets/icons/excel_editor',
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

  final String assetRoot;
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
        'topbar-sync' => Icons.auto_stories_rounded,
        _ => Icons.more_horiz_rounded,
      };
      return IconButton(
        key: asset == 'topbar-undo'
            ? const ValueKey('editor-undo')
            : asset == 'topbar-redo'
            ? const ValueKey('editor-redo')
            : null,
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
          assetPath: _toolbarIconPath(assetRoot, asset),
          assetColor: onPressed == null ? Colors.white54 : Colors.white,
          size: 21,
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
      centerTitle: assetRoot.contains('pptx_editor'),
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
          : _OfficeModeSelector(
              assetRoot: assetRoot,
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
              assetPath: '$assetRoot/menu/menu-share.svg',
              assetColor: Colors.white,
              size: 21,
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
            assetPath: _toolbarIconPath(assetRoot, 'topbar-more-horizontal'),
            assetColor: Colors.white,
            size: 21,
          ),
        ),
      ],
    );
  }
}

class _OfficeModeSelector extends StatelessWidget {
  const _OfficeModeSelector({
    required this.assetRoot,
    required this.value,
    required this.values,
    required this.enabled,
    required this.onChanged,
  });

  final String assetRoot;
  final EditorMode value;
  final List<EditorMode> values;
  final bool enabled;
  final ValueChanged<EditorMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return EditorModePicker<EditorMode>(
      value: value,
      values: values,
      label: (mode) => _label(mode, l),
      tooltip: _label(value, l),
      sheetTitle: l.tools,
      onChanged: enabled ? onChanged : null,
      compact: true,
      dropdownAssetPath: '$assetRoot/toolbar/topbar-dropdown-chevron.svg',
      iconAssetFor: assetRoot.contains('word_editor')
          ? (mode) => switch (mode) {
              EditorMode.annotate =>
                '$assetRoot/toolbar/word-tool-annotate.svg',
              EditorMode.draw => '$assetRoot/toolbar/word-tool-draw.svg',
              EditorMode.insert => '$assetRoot/toolbar/word-tool-insert.svg',
              EditorMode.sign => '$assetRoot/toolbar/word-tool-sign.svg',
              EditorMode.compose => '$assetRoot/toolbar/word-tool-edit.svg',
              _ => null,
            }
          : null,
    );
  }

  String _label(EditorMode mode, AppLocalizations l) =>
      assetRoot.contains('word_editor') && mode == EditorMode.annotate
      ? l.editorNote
      : mode.label(l);
}

String _toolbarIconPath(String assetRoot, String iconName) =>
    '$assetRoot/toolbar/$iconName.svg';

class OfficeActionBar extends StatelessWidget {
  const OfficeActionBar({
    super.key,
    this.assetRoot = 'assets/icons/excel_editor',
    required this.accent,
    required this.previewMode,
    required this.enabled,
    required this.onPreview,
    required this.onEdit,
    required this.onFullscreen,
    this.present = false,
    required this.onPrint,
  });

  final String assetRoot;
  final Color accent;
  final bool previewMode, enabled;
  final bool present;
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
        present
            ? (Localizations.localeOf(context).languageCode == 'vi'
                  ? 'Tr?nh chi?u'
                  : 'Present')
            : labels.wordFullScreen,
        present ? Icons.slideshow_rounded : Icons.fullscreen_rounded,
        onFullscreen,
        false,
        null,
      ),
      (
        l.printTool,
        Icons.print_outlined,
        onPrint,
        false,
        '$assetRoot/menu/menu-print.svg',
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

class OfficeMoreMenu {
  const OfficeMoreMenu._();

  static Future<String?> show(
    BuildContext context, {
    String assetRoot = 'assets/icons/excel_editor',
    required bool canSave,
    required bool canShare,
    bool canConvert = true,
  }) {
    final word = wordStrings(context);
    final wordLabels = WordLocalizations.of(context);
    final entries = <(String, String, String, bool, bool)>[
      (word.wordSave, 'menu-save', 'save', canSave, false),
      (word.wordSaveAs, 'menu-save-as', 'saveAs', canSave, false),
      if (canConvert)
        (
          wordLabels.wordConvertToPdf,
          'menu-export-pdf',
          'convert',
          true,
          false,
        ),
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
        final media = MediaQuery.of(dialogContext);
        final top = media.padding.top + kToolbarHeight + 2;
        final availableWidth = (media.size.width - 24)
            .clamp(0.0, double.infinity)
            .toDouble();
        final menuWidth = (media.size.width * .53)
            .clamp(208.0, 300.0)
            .clamp(0.0, availableWidth)
            .toDouble();
        final maxMenuHeight =
            (media.size.height -
                    media.viewInsets.bottom -
                    media.padding.bottom -
                    top -
                    8)
                .clamp(0.0, 560.0)
                .toDouble();
        return Stack(
          children: [
            Positioned(
              top: top,
              right: 14,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  width: menuWidth,
                  constraints: BoxConstraints(maxHeight: maxMenuHeight),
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
                    primary: false,
                    padding: EdgeInsets.zero,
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
                                assetPath: '$assetRoot/menu/${entry.$2}.svg',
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

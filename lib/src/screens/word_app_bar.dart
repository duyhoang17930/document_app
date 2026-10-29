import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart';
import 'word_ui_tokens.dart';
import 'word_asset_icon.dart';
import '../l10n/word_localizations.dart';
import 'word_tool_groups.dart';

class WordAppBar extends StatelessWidget implements PreferredSizeWidget {
  const WordAppBar({
    super.key,
    required this.mode,
    this.modes = const ['Edit', 'Paragraph', 'Insert', 'Draw', 'Review'],
    required this.onBack,
    required this.canUndo,
    required this.canRedo,
    required this.onUndo,
    required this.onRedo,
    this.onSelectMode,
    this.onModeChanged,
    required this.onToggleFit,
    required this.onMore,
    required this.documentName,
    required this.hasUnsavedChanges,
    this.isSaving = false,
    this.isEditingBlocked = false,
    this.readOnly = false,
    this.onSave,
    this.onDone,
    this.onSearch,
    this.onShare,
    this.textScale = 1,
  });
  final String mode, documentName;
  final List<String> modes;
  final VoidCallback onBack, onToggleFit, onMore;
  final VoidCallback? onUndo,
      onRedo,
      onSelectMode,
      onSave,
      onDone,
      onSearch,
      onShare;
  final ValueChanged<String>? onModeChanged;
  final bool canUndo,
      canRedo,
      hasUnsavedChanges,
      isSaving,
      isEditingBlocked,
      readOnly;
  final double textScale;
  @override
  Size get preferredSize => Size.fromHeight(
    readOnly ? kToolbarHeight : kToolbarHeight + 12 * textScale,
  );
  static String modeLabel(String m) => m;
  @override
  Widget build(BuildContext context) {
    final s = wordStrings(context);
    final compact = MediaQuery.sizeOf(context).width < 600;
    if (!readOnly) {
      Widget button(
        String id,
        String label,
        String asset,
        VoidCallback? action,
      ) => IconButton(
        key: ValueKey('editor-$id'),
        style: IconButton.styleFrom(
          minimumSize: Size.square(AppLayout.minHitTarget),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
        tooltip: label,
        onPressed: action,
        constraints: BoxConstraints.tightFor(
          width: AppLayout.minHitTarget,
          height: AppLayout.minHitTarget,
        ),
        padding: const EdgeInsets.all(6),
        icon: WordAssetIcon(
          'word_editor/toolbar/$asset',
          size: EditorGeometry.icon,
          color: action == null ? Colors.white38 : Colors.white,
          fitToBounds: true,
        ),
      );
      return AppBar(
        backgroundColor: WordUi.blueColor(context),
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 0,
        toolbarHeight: kToolbarHeight + 12 * textScale,
        leadingWidth: AppLayout.minHitTarget * 3,
        centerTitle: true,
        leading: Row(
          children: [
            button(
              'done',
              s.wordDone,
              'topbar-check',
              isSaving || isEditingBlocked ? null : onDone,
            ),
            button(
              'undo',
              s.wordUndo,
              'topbar-undo',
              canUndo && !isEditingBlocked ? onUndo : null,
            ),
            button(
              'redo',
              s.wordRedo,
              'topbar-redo',
              canRedo && !isEditingBlocked ? onRedo : null,
            ),
          ],
        ),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            WordModeSelector(
              mode: mode,
              modes: modes.where((value) => value != 'Paragraph').toList(),
              enabled: !isSaving && !isEditingBlocked,
              onChanged: onModeChanged ?? (_) => onSelectMode?.call(),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    documentName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: Colors.white),
                  ),
                ),
                if (hasUnsavedChanges)
                  Text(
                    ' *',
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: Colors.white),
                  ),
              ],
            ),
          ],
        ),
        actions: [
          if (!compact)
            button(
              'view',
              WordLocalizations.of(context).wordPageNavigation,
              'topbar-sync',
              isSaving ? null : onToggleFit,
            ),
          IconButton(
            key: const ValueKey('editor-save'),
            tooltip: s.wordSave,
            onPressed: isSaving || isEditingBlocked ? null : onSave,
            icon: isSaving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const WordAssetIcon(
                    'word_editor/menu/menu-save',
                    color: Colors.white,
                    size: EditorGeometry.icon,
                    fitToBounds: true,
                  ),
          ),
          if (!compact)
            TextButton(
              onPressed: isSaving || isEditingBlocked ? null : onDone,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                disabledForegroundColor: Colors.white54,
                minimumSize: Size(
                  AppLayout.minHitTarget,
                  AppLayout.minHitTarget,
                ),
              ),
              child: Text(s.wordDone),
            ),
          IconButton(
            key: const ValueKey('editor-more'),
            tooltip: s.wordMore,
            onPressed: isSaving ? null : onMore,
            icon: const WordAssetIcon(
              'word_editor/toolbar/topbar-more-horizontal',
              color: Colors.white,
              size: EditorGeometry.icon,
              fitToBounds: true,
            ),
          ),
        ],
      );
    }
    return AppBar(
      backgroundColor: WordUi.blueColor(context),
      foregroundColor: Colors.white,
      titleSpacing: 0,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: kToolbarHeight,
      leadingWidth: 48,
      leading: AppBackButton(
        tooltip: s.wordBack,
        onPressed: isSaving ? null : onBack,
        color: Colors.white,
        iconSize: EditorGeometry.icon,
      ),
      title: Text(
        '$documentName${hasUnsavedChanges ? ' *' : ''}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: Colors.white,
          fontFamily: 'SFProText',
          fontFamilyFallback: AppTypography.fallbackFamilies,
          fontSize: readOnly ? 16 : 15,
          fontWeight: FontWeight.w500,
        ),
      ),
      actions: [
        if (readOnly) ...[
          IconButton(
            tooltip: s.wordSearch,
            onPressed: onSearch,
            icon: const WordAssetIcon(
              'home/search',
              color: Colors.white,
              size: EditorGeometry.icon,
              fitToBounds: true,
            ),
          ),
          IconButton(
            tooltip: s.wordShare,
            onPressed: isSaving ? null : onShare,
            icon: const WordAssetIcon(
              'word_editor/menu/menu-share',
              color: Colors.white,
              size: EditorGeometry.icon,
              fitToBounds: true,
            ),
          ),
        ],
        if (!readOnly) ...[
          IconButton(
            tooltip: s.wordSave,
            onPressed: isSaving || isEditingBlocked ? null : onSave,
            icon: isSaving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const WordAssetIcon(
                    'word_editor/menu/menu-save',
                    color: Colors.white,
                    size: EditorGeometry.icon,
                    fitToBounds: true,
                  ),
          ),
          TextButton(
            onPressed: isSaving || isEditingBlocked ? null : onDone,
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              disabledForegroundColor: Colors.white54,
              minimumSize: const Size(48, 48),
            ),
            child: Text(s.wordDone),
          ),
        ],
        IconButton(
          tooltip: s.wordMore,
          onPressed: isSaving ? null : onMore,
          icon: const WordAssetIcon(
            'word_editor/toolbar/topbar-more-horizontal',
            color: Colors.white,
            size: EditorGeometry.icon,
            fitToBounds: true,
          ),
        ),
      ],
    );
  }
}

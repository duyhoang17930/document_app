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
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
  static String modeLabel(String m) => m;
  @override
  Widget build(BuildContext context) {
    final s = wordStrings(context);
    if (!readOnly) {
      Widget button(String label, String asset, VoidCallback? action) =>
          SizedBox(
            width: 34,
            height: 44,
            child: IconButton(
              style: IconButton.styleFrom(
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              tooltip: label,
              onPressed: action,
              constraints: const BoxConstraints(minWidth: 34, minHeight: 44),
              padding: const EdgeInsets.all(6),
              icon: WordAssetIcon(
                'word_editor/toolbar/$asset',
                size: 16,
                color: action == null ? Colors.white38 : Colors.white,
              ),
            ),
          );
      return AppBar(
        backgroundColor: WordUi.blueColor(context),
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 0,
        leadingWidth: 110,
        centerTitle: true,
        leading: Row(
          children: [
            button(
              s.wordDone,
              'topbar-check',
              isSaving || isEditingBlocked ? null : onDone,
            ),
            button(
              s.wordUndo,
              'topbar-undo',
              canUndo && !isEditingBlocked ? onUndo : null,
            ),
            button(
              s.wordRedo,
              'topbar-redo',
              canRedo && !isEditingBlocked ? onRedo : null,
            ),
          ],
        ),
        title: WordModeSelector(
          mode: mode,
          modes: modes.where((value) => value != 'Paragraph').toList(),
          enabled: !isSaving && !isEditingBlocked,
          onChanged: onModeChanged ?? (_) => onSelectMode?.call(),
        ),
        actions: [
          button(
            WordLocalizations.of(context).wordPageNavigation,
            'topbar-sync',
            isSaving ? null : onToggleFit,
          ),
          button(
            s.wordMore,
            'topbar-more-horizontal',
            isSaving ? null : onMore,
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
      leading: IconButton(
        tooltip: s.wordBack,
        onPressed: isSaving ? null : onBack,
        icon: const RotatedBox(
          quarterTurns: 2,
          child: WordAssetIcon(
            'settings/chevron-right',
            color: Colors.white,
            size: 16,
          ),
        ),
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
              size: 16,
            ),
          ),
          IconButton(
            tooltip: s.wordShare,
            onPressed: isSaving ? null : onShare,
            icon: const WordAssetIcon(
              'word_editor/menu/menu-share',
              color: Colors.white,
              size: 16,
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
                    size: 16,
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
            size: 16,
          ),
        ),
      ],
    );
  }
}

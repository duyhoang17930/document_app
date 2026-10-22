import 'package:flutter/material.dart';
import 'word_ui_tokens.dart';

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
  });
  final String mode, documentName;
  final List<String> modes;
  final VoidCallback onBack, onToggleFit, onMore;
  final VoidCallback? onUndo, onRedo, onSelectMode, onSave, onDone, onSearch;
  final ValueChanged<String>? onModeChanged;
  final bool canUndo,
      canRedo,
      hasUnsavedChanges,
      isSaving,
      isEditingBlocked,
      readOnly;
  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
  static IconData modeIcon(String m) => switch (m) {
    'Edit' => Icons.text_fields_rounded,
    'Paragraph' => Icons.format_align_left_rounded,
    'Insert' => Icons.add_box_outlined,
    'Draw' => Icons.draw_outlined,
    'Review' => Icons.rate_review_outlined,
    _ => Icons.article_outlined,
  };
  static String modeLabel(String m) => m;
  @override
  Widget build(BuildContext context) {
    final s = wordStrings(context);
    return AppBar(
      backgroundColor: WordUi.blue,
      foregroundColor: Colors.white,
      titleSpacing: 0,
      leading: IconButton(
        tooltip: s.wordBack,
        onPressed: isSaving ? null : onBack,
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      title: Text(
        '$documentName${hasUnsavedChanges ? ' *' : ''}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
      actions: [
        if (readOnly)
          IconButton(
            tooltip: s.wordSearch,
            onPressed: onSearch,
            icon: const Icon(Icons.search_rounded),
          ),
        if (!readOnly) ...[
          IconButton(
            tooltip: s.wordSave,
            onPressed: isSaving || isEditingBlocked ? null : onSave,
            icon: isSaving
                ? const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.save_outlined),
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
          icon: const Icon(Icons.more_horiz_rounded),
        ),
      ],
    );
  }
}

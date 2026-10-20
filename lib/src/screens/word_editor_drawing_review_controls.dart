part of 'word_editor_ui.dart';

class WordDrawToolbar extends StatelessWidget {
  const WordDrawToolbar({
    super.key,
    required this.isDrawingEnabled,
    required this.drawColor,
    required this.strokeWidth,
    required this.onToggleDraw,
    required this.onColorTap,
    required this.onThicknessTap,
    required this.onClear,
    this.onInsert,
    this.onDelete,
  });

  final bool isDrawingEnabled;
  final Color drawColor;
  final double strokeWidth;
  final VoidCallback onToggleDraw;
  final VoidCallback onColorTap;
  final VoidCallback onThicknessTap;
  final VoidCallback onClear;
  final VoidCallback? onInsert, onDelete;

  @override
  Widget build(BuildContext context) {
    final strings = WordLocalizations.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 72),
      decoration: BoxDecoration(
        color: OfficeAppColors.of(context).editorChrome,
        border: Border(
          bottom: BorderSide(color: OfficeAppColors.of(context).editorDivider),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            TextButton.icon(
              onPressed: onInsert,
              icon: const Icon(Icons.add_photo_alternate_rounded),
              label: Text(strings.wordMedia('insertDrawing')),
            ),
            const SizedBox(width: 12),
            InkWell(
              onTap: onToggleDraw,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _WordCompactSwitch(value: isDrawingEnabled),
                    const SizedBox(height: 4),
                    Text(
                      strings.wordUi('draw'),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 24),
            InkWell(
              onTap: onColorTap,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: drawColor,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.black12, width: 1.5),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      strings.wordUi('color'),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF757575),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 24),
            InkWell(
              onTap: onThicknessTap,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.gesture_rounded,
                      size: 22,
                      color: Color(0xFF757575),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      strings.wordUi('thickness'),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF757575),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 20),
            Container(width: 1, height: 28, color: const Color(0xFFE0E0E0)),
            const SizedBox(width: 20),
            IconButton(
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline_rounded),
              tooltip: strings.wordMedia('deleteDrawing'),
            ),
            InkWell(
              onTap: onClear,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.delete_outline_rounded,
                      size: 24,
                      color: Colors.black87,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      strings.wordMedia('clearDrawings'),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact switch pill with circle thumb showing 'x' when OFF (word_draw.jpg, word_evaluate.jpg).
class _WordCompactSwitch extends StatelessWidget {
  const _WordCompactSwitch({required this.value});

  final bool value;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 20,
      decoration: BoxDecoration(
        color: value ? const Color(0xFF2563EB) : const Color(0xFFE0E0E0),
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.all(2),
      alignment: value ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        width: 16,
        height: 16,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: value
            ? const Icon(
                Icons.check_rounded,
                size: 10,
                color: Color(0xFF2563EB),
              )
            : const Icon(
                Icons.close_rounded,
                size: 10,
                color: Color(0xFF9E9E9E),
              ),
      ),
    );
  }
}

/// Toolbar for "Đánh giá" mode (word_evaluate.jpg, word_evaluate_2.jpg).
class WordReviewToolbar extends StatelessWidget {
  const WordReviewToolbar({
    super.key,
    required this.trackChanges,
    required this.showChanges,
    required this.onToggleTrackChanges,
    required this.onToggleShowChanges,
    required this.onAccept,
    required this.onReject,
    required this.onComment,
    required this.onPrevious,
    required this.onNext,
    required this.onAuthor,
    this.hasSelection = false,
    this.hasChanges = false,
    this.hasComments = false,
    this.onPreviousChange,
    this.onNextChange,
    this.onAcceptAll,
    this.onRejectAll,
    this.onMarkupMode,
    this.markupMode = 'review',
  });

  final ValueChanged<String>? onMarkupMode;
  final String markupMode;
  final bool hasSelection, hasChanges, hasComments;
  final VoidCallback? onPreviousChange, onNextChange, onAcceptAll, onRejectAll;
  final bool trackChanges;
  final bool showChanges;
  final VoidCallback onToggleTrackChanges;
  final VoidCallback onToggleShowChanges;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final VoidCallback onComment;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onAuthor;

  @override
  Widget build(BuildContext context) {
    final strings = reviewStrings(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 72),
      decoration: BoxDecoration(
        color: OfficeAppColors.of(context).editorChrome,
        border: Border(
          bottom: BorderSide(color: OfficeAppColors.of(context).editorDivider),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            // Theo dõi thay đổi
            _buildToggleItem(
              label: strings.reviewTrack,
              value: trackChanges,
              onTap: onToggleTrackChanges,
            ),
            const SizedBox(width: 20),
            // Hiện Thay Đổi
            _buildToggleItem(
              label: strings.reviewShow,
              value: showChanges,
              onTap: onToggleShowChanges,
            ),
            const SizedBox(width: 20),
            if (onMarkupMode != null) ...[
              PopupMenuButton<String>(
                initialValue: markupMode,
                tooltip: strings.reviewMarkupMode,
                onSelected: onMarkupMode,
                itemBuilder: (_) => [
                  CheckedPopupMenuItem(
                    value: 'review',
                    checked: markupMode == 'review',
                    child: Text(strings.reviewAllMarkup),
                  ),
                  CheckedPopupMenuItem(
                    value: 'final',
                    checked: markupMode == 'final',
                    child: Text(strings.reviewNoMarkup),
                  ),
                  CheckedPopupMenuItem(
                    value: 'original',
                    checked: markupMode == 'original',
                    child: Text(strings.reviewOriginal),
                  ),
                ],
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.visibility_rounded, size: 22),
                    Text(switch (markupMode) {
                      'original' => strings.reviewOriginal,
                      'final' => strings.reviewNoMarkup,
                      _ => strings.reviewAllMarkup,
                    }, style: const TextStyle(fontSize: 10.5)),
                  ],
                ),
              ),
              const SizedBox(width: 20),
            ],
            // Chấp nhận
            _buildActionItem(
              customWidget: Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(
                  color: Color(0xFF81C784),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  size: 14,
                  color: Colors.white,
                ),
              ),
              label: strings.reviewAccept,
              onTap: hasSelection ? onAccept : null,
            ),
            const SizedBox(width: 20),
            // Từ chối
            _buildActionItem(
              customWidget: Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(
                  color: Color(0xFFE57373),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: Colors.white,
                ),
              ),
              label: strings.reviewReject,
              onTap: hasSelection ? onReject : null,
            ),
            const SizedBox(width: 16),
            _vDivider(),
            const SizedBox(width: 16),
            _buildActionItem(
              icon: Icons.skip_previous_rounded,
              label: strings.reviewPreviousChange,
              onTap: hasChanges ? onPreviousChange : null,
            ),
            const SizedBox(width: 20),
            _buildActionItem(
              icon: Icons.skip_next_rounded,
              label: strings.reviewNextChange,
              onTap: hasChanges ? onNextChange : null,
            ),
            const SizedBox(width: 20),
            _buildActionItem(
              icon: Icons.done_all_rounded,
              label: strings.reviewAcceptAll,
              onTap: hasChanges ? onAcceptAll : null,
            ),
            const SizedBox(width: 20),
            _buildActionItem(
              icon: Icons.remove_done_rounded,
              label: strings.reviewRejectAll,
              onTap: hasChanges ? onRejectAll : null,
            ),
            const SizedBox(width: 20),
            // Bình luận
            _buildActionItem(
              icon: Icons.add_comment_rounded,
              label: strings.reviewComment,
              onTap: onComment,
            ),
            const SizedBox(width: 20),
            // Trước
            _buildActionItem(
              icon: Icons.chat_bubble_outline_rounded,
              label: strings.reviewPrevious,
              onTap: hasComments ? onPrevious : null,
            ),
            const SizedBox(width: 20),
            // Tiếp theo
            _buildActionItem(
              icon: Icons.chat_bubble_outline_rounded,
              label: strings.reviewNext,
              onTap: hasComments ? onNext : null,
            ),
            const SizedBox(width: 16),
            _vDivider(),
            const SizedBox(width: 16),
            // Tác giả
            _buildActionItem(
              icon: Icons.person_outline_rounded,
              label: strings.reviewAuthor,
              iconColor: Colors.black87,
              textColor: Colors.black87,
              onTap: onAuthor,
            ),
          ],
        ),
      ),
    );
  }

  Widget _vDivider() =>
      Container(width: 1, height: 32, color: const Color(0xFFE0E0E0));

  Widget _buildToggleItem({
    required String label,
    required bool value,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _WordCompactSwitch(value: value),
            const SizedBox(height: 3),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 10.5,
                color: Colors.black87,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionItem({
    IconData? icon,
    Widget? customWidget,
    required String label,
    Color iconColor = const Color(0xFF9E9E9E),
    Color textColor = const Color(0xFF9E9E9E),
    required VoidCallback? onTap,
  }) {
    return EditorActionButton(
      action: EditorActionView(
        id: 'word-review-${icon?.codePoint ?? label}',
        label: label,
        icon: icon ?? Icons.check_circle_outline_rounded,
        onPressed: onTap,
      ),
    );
  }
}

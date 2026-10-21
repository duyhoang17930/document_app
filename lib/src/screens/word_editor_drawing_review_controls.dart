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
    return EditorChromeRibbon(
      actions: [
        EditorActionView(
          id: 'word-insert-drawing',
          label: strings.wordMedia('insertDrawing'),
          icon: Icons.add_photo_alternate_rounded,
          onPressed: onInsert,
          assetPath: WordEditorAssets.toolbar('insert-image'),
        ),
        EditorActionView(
          id: 'word-toggle-draw',
          label: strings.wordUi('draw'),
          icon: Icons.draw_rounded,
          selected: isDrawingEnabled,
          onPressed: onToggleDraw,
          assetPath: WordEditorAssets.toolbar('draw-toggle-off'),
        ),
        EditorActionView(
          id: 'word-draw-color',
          label: strings.wordUi('color'),
          icon: Icons.palette_rounded,
          value: editorColorHex(drawColor),
          onPressed: onColorTap,
          assetPath: WordEditorAssets.toolbar('draw-color'),
        ),
        EditorActionView(
          id: 'word-draw-thickness',
          label: strings.wordUi('thickness'),
          icon: Icons.line_weight_rounded,
          value: strokeWidth.toString(),
          onPressed: onThicknessTap,
          assetPath: WordEditorAssets.toolbar('draw-thickness'),
        ),
        EditorActionView(
          id: 'word-delete-drawing',
          label: strings.wordMedia('deleteDrawing'),
          icon: Icons.delete_outline_rounded,
          onPressed: onDelete,
          assetPath: WordEditorAssets.toolbar('draw-delete'),
        ),
        EditorActionView(
          id: 'word-clear-drawings',
          label: strings.wordMedia('clearDrawings'),
          icon: Icons.clear_all_rounded,
          onPressed: onClear,
        ),
      ],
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
              id: 'word-review-track',
              label: strings.reviewTrack,
              value: trackChanges,
              onTap: onToggleTrackChanges,
            ),
            const SizedBox(width: 20),
            // Hiện Thay Đổi
            _buildToggleItem(
              id: 'word-review-show',
              label: strings.reviewShow,
              value: showChanges,
              onTap: onToggleShowChanges,
            ),
            const SizedBox(width: 20),
            if (onMarkupMode != null) ...[
              PopupMenuButton<String>(
                popUpAnimationStyle: AppMotion.sheet(context),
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
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const AppIconifyMaterial(
                        Icons.visibility_rounded,
                        size: 22,
                      ),
                      Text(switch (markupMode) {
                        'original' => strings.reviewOriginal,
                        'final' => strings.reviewNoMarkup,
                        _ => strings.reviewAllMarkup,
                      }, style: const TextStyle(fontSize: 10.5)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 20),
            ],
            // Chấp nhận
            _buildActionItem(
              icon: Icons.check_circle_rounded,
              id: 'word-review-accept',
              label: strings.reviewAccept,
              onTap: hasSelection ? onAccept : null,
            ),
            const SizedBox(width: 20),
            // Từ chối
            _buildActionItem(
              icon: Icons.cancel_rounded,
              id: 'word-review-reject',
              label: strings.reviewReject,
              onTap: hasSelection ? onReject : null,
            ),
            const SizedBox(width: 16),
            _vDivider(context),
            const SizedBox(width: 16),
            _buildActionItem(
              icon: Icons.skip_previous_rounded,
              id: 'word-review-previous-change',
              label: strings.reviewPreviousChange,
              onTap: hasChanges ? onPreviousChange : null,
            ),
            const SizedBox(width: 20),
            _buildActionItem(
              icon: Icons.skip_next_rounded,
              id: 'word-review-next-change',
              label: strings.reviewNextChange,
              onTap: hasChanges ? onNextChange : null,
            ),
            const SizedBox(width: 20),
            _buildActionItem(
              icon: Icons.done_all_rounded,
              id: 'word-review-accept-all',
              label: strings.reviewAcceptAll,
              onTap: hasChanges ? onAcceptAll : null,
            ),
            const SizedBox(width: 20),
            _buildActionItem(
              icon: Icons.remove_done_rounded,
              id: 'word-review-reject-all',
              label: strings.reviewRejectAll,
              onTap: hasChanges ? onRejectAll : null,
            ),
            const SizedBox(width: 20),
            // Bình luận
            _buildActionItem(
              icon: Icons.add_comment_rounded,
              id: 'word-review-comment',
              label: strings.reviewComment,
              onTap: onComment,
            ),
            const SizedBox(width: 20),
            // Trước
            _buildActionItem(
              icon: Icons.chat_bubble_outline_rounded,
              id: 'word-review-previous-comment',
              label: strings.reviewPrevious,
              onTap: hasComments ? onPrevious : null,
            ),
            const SizedBox(width: 20),
            // Tiếp theo
            _buildActionItem(
              icon: Icons.chat_bubble_outline_rounded,
              id: 'word-review-next-comment',
              label: strings.reviewNext,
              onTap: hasComments ? onNext : null,
            ),
            const SizedBox(width: 16),
            _vDivider(context),
            const SizedBox(width: 16),
            // Tác giả
            _buildActionItem(
              icon: Icons.person_outline_rounded,
              id: 'word-review-author',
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

  Widget _vDivider(BuildContext context) => Container(
    width: 1,
    height: 32,
    color: OfficeAppColors.of(context).editorDivider,
  );

  Widget _buildToggleItem({
    required String id,
    required String label,
    required bool value,
    required VoidCallback? onTap,
  }) {
    return EditorActionButton(
      action: EditorActionView(
        id: id,
        label: label,
        icon: value ? Icons.toggle_on_rounded : Icons.toggle_off_rounded,
        selected: value,
        onPressed: onTap,
        assetPath: WordEditorAssets.toolbar(
          id == 'word-review-track'
              ? 'review-track-changes-off'
              : 'review-show-changes-off',
        ),
      ),
    );
  }

  Widget _buildActionItem({
    required String id,
    IconData? icon,
    required String label,
    Color iconColor = const Color(0xFF9E9E9E),
    Color textColor = const Color(0xFF9E9E9E),
    required VoidCallback? onTap,
  }) {
    return EditorActionButton(
      action: EditorActionView(
        id: id,
        label: label,
        icon: icon ?? Icons.check_circle_outline_rounded,
        onPressed: onTap,
        assetPath: _reviewAsset(id),
      ),
    );
  }

  String? _reviewAsset(String id) => switch (id) {
    'word-review-accept' ||
    'word-review-accept-all' => WordEditorAssets.toolbar('review-accept'),
    'word-review-reject' ||
    'word-review-reject-all' => WordEditorAssets.toolbar('review-reject'),
    'word-review-comment' => WordEditorAssets.toolbar('review-comment'),
    'word-review-previous-comment' => WordEditorAssets.toolbar(
      'review-previous-comment',
    ),
    'word-review-next-comment' => WordEditorAssets.toolbar(
      'review-next-comment',
    ),
    'word-review-author' => WordEditorAssets.toolbar('review-author'),
    _ => null,
  };
}

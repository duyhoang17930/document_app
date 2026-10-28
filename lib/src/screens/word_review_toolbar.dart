import 'package:flutter/material.dart';
import 'word_ribbon.dart';
import 'word_asset_icon.dart';
import 'word_review_panel.dart' show reviewStrings;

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
    final s = reviewStrings(context);
    Widget action(
      String label,
      String asset,
      VoidCallback? callback, {
      bool colors = false,
    }) => WordRibbonAction(
      label: label,
      asset: asset,
      onPressed: callback,
      preserveColors: colors,
    );
    return WordRibbon(
      children: [
        WordRibbonAction(
          label: s.reviewTrack,
          onPressed: onToggleTrackChanges,
          selected: trackChanges,
          icon: WordRibbonToggle(
            value: trackChanges,
            onChanged: onToggleTrackChanges,
          ),
        ),
        WordRibbonAction(
          label: s.reviewShow,
          onPressed: onToggleShowChanges,
          selected: showChanges,
          icon: WordRibbonToggle(
            value: showChanges,
            onChanged: onToggleShowChanges,
          ),
        ),
        action(
          s.reviewAccept,
          'review-accept',
          hasSelection ? onAccept : null,
          colors: true,
        ),
        action(
          s.reviewReject,
          'review-reject',
          hasSelection ? onReject : null,
          colors: true,
        ),
        const WordRibbonDivider(),
        action(s.reviewComment, 'review-comment', onComment, colors: true),
        action(
          s.reviewPrevious,
          'review-previous-comment',
          hasComments ? onPrevious : null,
          colors: true,
        ),
        action(
          s.reviewNext,
          'review-next-comment',
          hasComments ? onNext : null,
          colors: true,
        ),
        const WordRibbonDivider(),
        action(s.reviewAuthor, 'review-author', onAuthor),
        const WordRibbonDivider(),
        action(
          s.reviewPreviousChange,
          'review-previous-comment',
          hasChanges ? onPreviousChange : null,
        ),
        action(
          s.reviewNextChange,
          'review-next-comment',
          hasChanges ? onNextChange : null,
        ),
        action(
          s.reviewAcceptAll,
          'review-accept',
          hasChanges ? onAcceptAll : null,
          colors: true,
        ),
        action(
          s.reviewRejectAll,
          'review-reject',
          hasChanges ? onRejectAll : null,
          colors: true,
        ),
        if (onMarkupMode != null)
          PopupMenuButton<String>(
            initialValue: markupMode,
            onSelected: onMarkupMode,
            itemBuilder: (_) => [
              for (final mode in ['review', 'final', 'original'])
                PopupMenuItem(
                  value: mode,
                  child: Text(switch (mode) {
                    'original' => s.reviewOriginal,
                    'final' => s.reviewNoMarkup,
                    _ => s.reviewAllMarkup,
                  }),
                ),
            ],
            icon: const WordAssetIcon(
              'word_editor/toolbar/topbar-more-horizontal',
              size: 22,
            ),
          ),
      ],
    );
  }
}

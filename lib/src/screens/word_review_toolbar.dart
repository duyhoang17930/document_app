import 'package:flutter/material.dart';
import 'word_ui_tokens.dart';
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
    Widget action(String label, IconData icon, VoidCallback? callback) =>
        TextButton.icon(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: callback,
          icon: Icon(icon, size: 22),
          label: Text(label),
        );
    Widget toggle(String label, bool value, VoidCallback callback) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Switch(value: value, onChanged: (_) => callback()),
        Flexible(child: Text(label)),
      ],
    );
    return Material(
      color: WordUi.surface(context),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            SizedBox(
              width: 220,
              child: toggle(s.reviewTrack, trackChanges, onToggleTrackChanges),
            ),
            SizedBox(
              width: 220,
              child: toggle(s.reviewShow, showChanges, onToggleShowChanges),
            ),
            if (onMarkupMode != null)
              DropdownButton<String>(
                value: markupMode,
                onChanged: (value) {
                  if (value != null) onMarkupMode!(value);
                },
                items: [
                  for (final mode in ['review', 'final', 'original'])
                    DropdownMenuItem(
                      value: mode,
                      child: Text(switch (mode) {
                        'original' => s.reviewOriginal,
                        'final' => s.reviewNoMarkup,
                        _ => s.reviewAllMarkup,
                      }),
                    ),
                ],
              ),
            action(
              s.reviewAccept,
              Icons.done_rounded,
              hasSelection ? onAccept : null,
            ),
            action(
              s.reviewReject,
              Icons.close_rounded,
              hasSelection ? onReject : null,
            ),
            action(
              s.reviewPreviousChange,
              Icons.skip_previous_rounded,
              hasChanges ? onPreviousChange : null,
            ),
            action(
              s.reviewNextChange,
              Icons.skip_next_rounded,
              hasChanges ? onNextChange : null,
            ),
            action(
              s.reviewAcceptAll,
              Icons.done_all_rounded,
              hasChanges ? onAcceptAll : null,
            ),
            action(
              s.reviewRejectAll,
              Icons.remove_done_rounded,
              hasChanges ? onRejectAll : null,
            ),
            action(s.reviewComment, Icons.add_comment_outlined, onComment),
            action(
              s.reviewPrevious,
              Icons.arrow_back_rounded,
              hasComments ? onPrevious : null,
            ),
            action(
              s.reviewNext,
              Icons.arrow_forward_rounded,
              hasComments ? onNext : null,
            ),
            action(s.reviewAuthor, Icons.person_outline_rounded, onAuthor),
          ],
        ),
      ),
    );
  }
}

import 'package:document_app/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:document_app/engines/docx/src/word_review.dart';
import '../l10n/app_localizations.dart';

AppLocalizations reviewStrings(BuildContext context) =>
    Localizations.of<AppLocalizations>(context, AppLocalizations) ??
    lookupAppLocalizations(
      Localizations.maybeLocaleOf(context) ?? const Locale('en'),
    );

class WordReviewPanel extends StatelessWidget {
  const WordReviewPanel({
    required this.state,
    required this.onChange,
    required this.onComment,
    this.onEditComment,
    this.onDeleteComment,
    super.key,
  });
  final WordReviewState state;
  final ValueChanged<String> onChange, onComment;
  final ValueChanged<String>? onEditComment, onDeleteComment;

  @override
  Widget build(BuildContext context) {
    final strings = reviewStrings(context);
    final entries = [
      ...(state.showChanges ? state.changes : <WordReviewEntry>[]),
      ...state.comments,
    ];
    return SizedBox(
      key: const ValueKey('word-review-panel'),
      height: entries.isEmpty && !state.hasUnsupportedChanges ? 38 : 126,
      child: entries.isEmpty && !state.hasUnsupportedChanges
          ? Center(child: Text(strings.reviewEmpty))
          : ListView.builder(
              itemCount: entries.length + (state.hasUnsupportedChanges ? 1 : 0),
              itemBuilder: (context, index) {
                if (state.hasUnsupportedChanges && index == 0) {
                  return Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(strings.reviewUnsupported),
                  );
                }
                final entry =
                    entries[index - (state.hasUnsupportedChanges ? 1 : 0)];
                final comment = entry.kind == 'comment';
                final label = comment
                    ? strings.reviewComment
                    : switch (entry.kind) {
                        'ins' ||
                        'insert' ||
                        'insertion' => strings.reviewInsertion,
                        'del' ||
                        'delete' ||
                        'deletion' => strings.reviewDeletion,
                        'replacement' => strings.reviewReplacement,
                        'move' => strings.reviewMove,
                        'structural' => strings.reviewStructural,
                        _ => strings.reviewFormatting,
                      };
                return ListTile(
                  key: ValueKey('review-${entry.kind}-${entry.id}'),
                  dense: true,
                  selected: comment
                      ? state.activeCommentId == entry.id
                      : state.activeChangeId == entry.id,
                  leading: AppIconifyMaterial(
                    comment ? Icons.comment_outlined : Icons.track_changes,
                  ),
                  title: Text(
                    '$label · ${entry.author.isEmpty ? strings.reviewUnknownAuthor : entry.author}',
                  ),
                  subtitle: Text(
                    [
                      entry.text.replaceAll('\f', strings.wordPageBreak),
                      entry.anchorText.isEmpty ? '' : '“${entry.anchorText}”',
                      entry.date,
                    ].where((s) => s.isNotEmpty).join('\n'),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: comment
                      ? PopupMenuButton<String>(
                          onSelected: (action) => action == 'edit'
                              ? onEditComment?.call(entry.id)
                              : onDeleteComment?.call(entry.id),
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'edit',
                              child: Text(strings.reviewEditComment),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(strings.reviewDeleteComment),
                            ),
                          ],
                        )
                      : null,
                  onTap: () =>
                      comment ? onComment(entry.id) : onChange(entry.id),
                );
              },
            ),
    );
  }
}

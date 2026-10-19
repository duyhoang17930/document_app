/// Serializable review state shared by the native and WebView editors.
class WordReviewEntry {
  const WordReviewEntry({
    required this.id,
    required this.kind,
    required this.author,
    required this.text,
    this.date = '',
    this.anchorText = '',
    this.paragraph = -1,
  });
  final String id, kind, author, text, date, anchorText;
  final int paragraph;
  factory WordReviewEntry.fromJson(Map<String, dynamic> value) =>
      WordReviewEntry(
        id: value['id'] as String,
        kind: value['kind'] as String,
        author: value['author'] as String? ?? '',
        text: value['text'] as String? ?? '',
        date: value['date'] as String? ?? '',
        anchorText: value['anchorText'] as String? ?? '',
        paragraph: value['paragraph'] as int? ?? -1,
      );
}

class WordReviewState {
  const WordReviewState({
    this.tracking = false,
    this.showChanges = true,
    this.markupMode = 'review',
    this.hasUnsupportedChanges = false,
    this.author = 'User',
    this.changes = const [],
    this.comments = const [],
    this.activeCommentId,
    this.activeChangeId,
  });
  final bool tracking, showChanges, hasUnsupportedChanges;
  final String author, markupMode;
  final String? activeCommentId, activeChangeId;
  final List<WordReviewEntry> changes, comments;
  factory WordReviewState.fromJson(Map<String, dynamic> value) =>
      WordReviewState(
        tracking: value['tracking'] == true,
        showChanges: value['showChanges'] != false,
        author: value['author'] as String? ?? 'User',
        markupMode: value['markupMode'] as String? ?? 'review',
        hasUnsupportedChanges: value['hasUnsupportedChanges'] == true,
        activeCommentId: value['activeCommentId'] as String?,
        activeChangeId: value['activeChangeId'] as String?,
        changes: (value['changes'] as List? ?? [])
            .map(
              (e) =>
                  WordReviewEntry.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList(),
        comments: (value['comments'] as List? ?? [])
            .map(
              (e) =>
                  WordReviewEntry.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList(),
      );
}

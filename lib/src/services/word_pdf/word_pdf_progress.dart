enum WordPdfStage {
  preparing,
  rendering,
  validating,
  saving,
  completed,
  cancelling,
  cancelled,
  failed,
}

/// Page counts describe rendering only, never a weighted overall percentage.
class WordPdfProgress {
  const WordPdfProgress(this.stage, {this.completedPages = 0, this.totalPages});
  final WordPdfStage stage;
  final int completedPages;
  final int? totalPages;
  double? get fraction =>
      stage == WordPdfStage.rendering && totalPages != null && totalPages! > 0
      ? completedPages / totalPages!
      : null;

  static WordPdfProgress? fromNative(Object? arguments, String jobId) {
    if (arguments is! Map || arguments['id'] != jobId) return null;
    final done = arguments['completedPages'], total = arguments['totalPages'];
    if (done is! int ||
        total is! int ||
        total < 1 ||
        total > 500 ||
        done < 0 ||
        done > total) {
      return null;
    }
    return WordPdfProgress(
      WordPdfStage.rendering,
      completedPages: done,
      totalPages: total,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WordPdfProgress &&
      other.stage == stage &&
      other.completedPages == completedPages &&
      other.totalPages == totalPages;
  @override
  int get hashCode => Object.hash(stage, completedPages, totalPages);
}

typedef WordPdfProgressCallback = void Function(WordPdfProgress progress);

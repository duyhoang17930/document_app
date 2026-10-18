import 'package:flutter/foundation.dart';
import 'word_pdf_cancel.dart';
import 'word_pdf_progress.dart';

typedef WordPdfWork<T> =
    Future<T> Function(
      WordPdfCancellation cancel,
      WordPdfProgressCallback report,
    );

/// One user request, with a new identity for each retry. Cancelling stays
/// visible until its actual work has settled; late results never get published.
class WordPdfTask<T> extends ValueNotifier<WordPdfProgress> {
  WordPdfTask({required this.work})
    : super(const WordPdfProgress(WordPdfStage.preparing));
  final WordPdfWork<T> work;
  WordPdfCancellation? _cancel;
  int _jobId = 0;
  bool _running = false, _closed = false;
  T? result;
  Object? error;
  int get jobId => _jobId;

  Future<void> start() async {
    if (_closed || _running) return;
    final id = ++_jobId;
    final cancel = WordPdfCancellation();
    _cancel = cancel;
    _running = true;
    result = null;
    error = null;
    value = const WordPdfProgress(WordPdfStage.preparing);
    void report(WordPdfProgress next) {
      if (_closed || id != _jobId || cancel.isCancelled || !_running) return;
      if (next.stage.index > WordPdfStage.saving.index ||
          next.stage.index < value.stage.index) {
        return;
      }
      if (next.stage == WordPdfStage.rendering && next.totalPages != null) {
        if (next.totalPages! < 1 ||
            next.completedPages < 0 ||
            next.completedPages > next.totalPages!) {
          return;
        }
        if (value.stage == WordPdfStage.rendering &&
            value.totalPages != null &&
            (next.totalPages != value.totalPages ||
                next.completedPages < value.completedPages)) {
          return;
        }
      }
      value = next;
    }

    try {
      final output = await work(cancel, report);
      cancel.check();
      if (_closed || id != _jobId) return;
      result = output;
      value = const WordPdfProgress(WordPdfStage.completed);
    } catch (failure) {
      if (_closed || id != _jobId) return;
      if (cancel.isCancelled || failure is WordPdfCancelled) {
        value = const WordPdfProgress(WordPdfStage.cancelled);
      } else {
        error = failure;
        value = const WordPdfProgress(WordPdfStage.failed);
      }
    } finally {
      if (id == _jobId) _running = false;
    }
  }

  void cancel() {
    if (_closed || !_running || _cancel!.isCancelled) return;
    value = const WordPdfProgress(WordPdfStage.cancelling);
    _cancel!.cancel();
  }

  @override
  void dispose() {
    if (_closed) return;
    _closed = true;
    ++_jobId;
    _cancel?.cancel();
    super.dispose();
  }
}

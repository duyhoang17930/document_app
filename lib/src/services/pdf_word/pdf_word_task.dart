import 'package:flutter/foundation.dart';
import 'pdf_word_model.dart';

typedef PdfWordWork<T> =
    Future<T> Function(
      PdfWordCancellation cancel,
      void Function(PdfWordProgress) report,
    );

/// One conversion, independent of DOCX editor locks. Retry creates a fresh job.
class PdfWordTask<T> extends ValueNotifier<PdfWordProgress> {
  PdfWordTask({required this.work})
    : super(const PdfWordProgress(PdfWordStage.analyzing));
  final PdfWordWork<T> work;
  PdfWordCancellation? _cancel;
  bool _closed = false, _running = false;
  int _job = 0;
  T? result;
  Object? error;
  VoidCallback? onDisposed;
  PdfWordStage? failedStage;
  int get jobId => _job;
  Future<void> start() async {
    if (_closed || _running) return;
    final job = ++_job, cancel = PdfWordCancellation();
    _cancel = cancel;
    _running = true;
    result = null;
    error = null;
    failedStage = null;
    value = const PdfWordProgress(PdfWordStage.analyzing);
    void report(PdfWordProgress progress) {
      if (_closed || job != _job || cancel.isCancelled || !_running) return;
      if (progress.stage.index > PdfWordStage.publishing.index ||
          (progress.totalPages != null &&
              (progress.totalPages! < 1 ||
                  progress.completedPages < 0 ||
                  progress.completedPages > progress.totalPages!))) {
        return;
      }
      value = progress;
    }

    try {
      final output = await work(cancel, report);
      cancel.check();
      if (_closed || job != _job) return;
      result = output;
      value = const PdfWordProgress(PdfWordStage.completed);
    } catch (failure) {
      if (_closed || job != _job) return;
      if (cancel.isCancelled || failure is PdfWordCancelled) {
        value = const PdfWordProgress(PdfWordStage.cancelled);
      } else {
        error = failure;
        failedStage = value.stage;
        value = const PdfWordProgress(PdfWordStage.failed);
      }
    } finally {
      if (job == _job) _running = false;
    }
  }

  void cancel() {
    if (_closed || !_running || _cancel!.isCancelled) return;
    value = const PdfWordProgress(PdfWordStage.cancelling);
    _cancel!.cancel();
  }

  @override
  void dispose() {
    if (_closed) return;
    _closed = true;
    ++_job;
    _cancel?.cancel();
    onDisposed?.call();
    super.dispose();
  }
}

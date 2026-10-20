import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/src/services/pdf_word/pdf_word_task.dart';
import 'package:document_app/src/services/pdf_word/pdf_word_model.dart';

void main() {
  test(
    'cancel waits for work, suppresses late callbacks and allows fresh retry',
    () async {
      var gate = Completer<void>(), runs = 0;
      late void Function(PdfWordProgress) lateReport;
      final task = PdfWordTask<String>(
        work: (cancel, report) async {
          runs++;
          lateReport = report;
          await gate.future;
          report(const PdfWordProgress(PdfWordStage.publishing));
          cancel.check();
          return 'published';
        },
      );
      addTearDown(task.dispose);
      final pending = task.start();
      task.cancel();
      expect(task.value.stage, PdfWordStage.cancelling);
      lateReport(const PdfWordProgress(PdfWordStage.building));
      expect(task.value.stage, PdfWordStage.cancelling);
      gate.complete();
      await pending;
      expect(task.value.stage, PdfWordStage.cancelled);
      expect(task.result, isNull);
      final old = lateReport;
      gate = Completer<void>();
      final retry = task.start();
      old(const PdfWordProgress(PdfWordStage.publishing));
      expect(task.value.stage, PdfWordStage.analyzing);
      gate.complete();
      await retry;
      expect(runs, 2);
      expect(task.result, 'published');
      expect(task.jobId, 2);
    },
  );
  test(
    'failure identifies stage, retry settles, dispose cancels native owner',
    () async {
      var fail = true;
      late PdfWordCancellation token;
      final task = PdfWordTask<int>(
        work: (cancel, report) async {
          token = cancel;
          report(
            const PdfWordProgress(
              PdfWordStage.recognizing,
              completedPages: 1,
              totalPages: 10,
            ),
          );
          if (fail) throw const PdfWordFailure('ocr-no-text', page: 2);
          return 3;
        },
      );
      await task.start();
      expect(task.failedStage, PdfWordStage.recognizing);
      expect(task.value.stage, PdfWordStage.failed);
      fail = false;
      await task.start();
      expect(task.result, 3);
      task.dispose();
      expect(token.isCancelled, isTrue);
    },
  );
}

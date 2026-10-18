import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_progress.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_task.dart';

void main() {
  test('page progress is real and completion waits for publication', () async {
    late WordPdfProgressCallback report;
    final saved = Completer<String>();
    final task = WordPdfTask<String>(
      work: (_, update) {
        report = update;
        return saved.future;
      },
    );
    addTearDown(task.dispose);
    final pending = task.start();
    expect(task.value.fraction, isNull);
    report(
      const WordPdfProgress(
        WordPdfStage.rendering,
        completedPages: 8,
        totalPages: 12,
      ),
    );
    expect(task.value.fraction, 8 / 12);
    report(
      const WordPdfProgress(
        WordPdfStage.rendering,
        completedPages: 12,
        totalPages: 12,
      ),
    );
    expect(task.value.fraction, 1);
    report(const WordPdfProgress(WordPdfStage.validating));
    expect(task.value.fraction, isNull);
    report(const WordPdfProgress(WordPdfStage.saving));
    report(const WordPdfProgress(WordPdfStage.completed));
    expect(task.value.stage, WordPdfStage.saving);
    expect(task.result, isNull);
    // A queued page callback may not move validation/saving backwards.
    report(
      const WordPdfProgress(
        WordPdfStage.rendering,
        completedPages: 9,
        totalPages: 12,
      ),
    );
    expect(task.value.stage, WordPdfStage.saving);
    saved.complete('new.pdf');
    await pending;
    expect(task.value.stage, WordPdfStage.completed);
    expect(task.result, 'new.pdf');
  });

  test(
    'cancel waits for work, ignores late callbacks/results, then allows a fresh job',
    () async {
      final gates = <Completer<String>>[];
      final callbacks = <WordPdfProgressCallback>[];
      final task = WordPdfTask<String>(
        work: (_, report) {
          callbacks.add(report);
          final gate = Completer<String>();
          gates.add(gate);
          return gate.future;
        },
      );
      addTearDown(task.dispose);
      final first = task.start();
      await task.start();
      expect(gates, hasLength(1));
      final id = task.jobId;
      task.cancel();
      task.cancel();
      expect(task.value.stage, WordPdfStage.cancelling);
      callbacks.first(
        const WordPdfProgress(
          WordPdfStage.rendering,
          completedPages: 10,
          totalPages: 12,
        ),
      );
      expect(task.value.stage, WordPdfStage.cancelling);
      gates.first.complete('late.pdf');
      await first;
      expect(task.result, isNull);
      expect(task.value.stage, WordPdfStage.cancelled);
      final second = task.start();
      expect(task.jobId, greaterThan(id));
      callbacks.first(const WordPdfProgress(WordPdfStage.saving));
      expect(task.value.stage, WordPdfStage.preparing);
      gates.last.complete('retry.pdf');
      await second;
      expect(task.result, 'retry.pdf');
    },
  );

  test(
    'export or storage errors stay failed; retry replaces the old job',
    () async {
      var attempts = 0;
      final task = WordPdfTask<String>(
        work: (_, report) async {
          attempts++;
          if (attempts == 1) throw StateError('snapshot');
          report(const WordPdfProgress(WordPdfStage.saving));
          if (attempts == 2) throw StateError('storage');
          return 'valid.pdf';
        },
      );
      addTearDown(task.dispose);
      for (var i = 0; i < 2; i++) {
        await task.start();
        expect(task.value.stage, WordPdfStage.failed);
        expect(task.result, isNull);
      }
      await task.start();
      expect(task.value.stage, WordPdfStage.completed);
      expect(task.error, isNull);
    },
  );

  test(
    'dispose invalidates every callback and consumes a late error',
    () async {
      final gate = Completer<String>();
      late WordPdfProgressCallback report;
      final task = WordPdfTask<String>(
        work: (_, update) {
          report = update;
          return gate.future;
        },
      );
      final pending = task.start();
      task.dispose();
      report(const WordPdfProgress(WordPdfStage.saving));
      gate.completeError(StateError('late'));
      await pending;
      expect(task.result, isNull);
    },
  );

  test('native protocol validates identity and page counts', () {
    expect(
      WordPdfProgress.fromNative({
        'id': 'new',
        'completedPages': 8,
        'totalPages': 12,
      }, 'new')!.fraction,
      8 / 12,
    );
    for (final args in [
      {'id': 'old', 'completedPages': 8, 'totalPages': 12},
      {'id': 'new', 'completedPages': 13, 'totalPages': 12},
      {'id': 'new', 'completedPages': -1, 'totalPages': 12},
      {'id': 'new', 'completedPages': 0, 'totalPages': 0},
      {'id': 'new', 'completedPages': 0.5, 'totalPages': 12},
    ]) {
      expect(WordPdfProgress.fromNative(args, 'new'), isNull);
    }
  });
}

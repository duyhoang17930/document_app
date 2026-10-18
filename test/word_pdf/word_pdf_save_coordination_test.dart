import 'dart:async';
import 'package:document_app/engines/docx/src/persistence/word_save_coordinator.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_task.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _Snapshot implements WordSaveSnapshot {
  const _Snapshot(this.revision);
  @override
  final int revision;
}

void main() {
  for (final outcome in ['success', 'failure', 'cancel']) {
    test('Save and autosave continue while PDF is pending and after $outcome', () async {
      final saved = <int>[], drafts = <int>[];
      var activeExports = 0, maximumExports = 0;
      final saver = WordSaveCoordinator<_Snapshot>(
        config: const WordAutosaveConfig(debounce: Duration(days: 1)),
        capture: (revision) async {
          activeExports++;
          if (activeExports > maximumExports) maximumExports = activeExports;
          await Future<void>.delayed(Duration.zero);
          activeExports--;
          return _Snapshot(revision);
        },
        writeDraft: (s) async => drafts.add(s.revision),
        writeSource: (s) async => saved.add(s.revision),
      );
      addTearDown(saver.dispose);
      final rendering = Completer<void>(), started = Completer<void>();
      final task = WordPdfTask<int>(work: (cancel, _) async {
        final snapshot = await saver.exclusive((s) async => s);
        started.complete();
        await rendering.future;
        cancel.check();
        if (outcome == 'failure') throw StateError('synthetic render failure');
        return snapshot.revision;
      });
      addTearDown(task.dispose);
      saver.changed();
      final work = task.start();
      await started.future;
      // Rendering/print cleanup must not retain the document export pipeline.
      saver.changed();
      await saver.save().timeout(const Duration(seconds: 2));
      expect(saved, [2]);
      saver.changed();
      await saver.flushDraft().timeout(const Duration(seconds: 2));
      expect(drafts, [3]);
      if (outcome == 'cancel') task.cancel();
      rendering.complete();
      await work;
      expect(task.value.stage, switch (outcome) {
        'success' => WordPdfStage.completed,
        'failure' => WordPdfStage.failed,
        _ => WordPdfStage.cancelled,
      });
      saver.changed();
      await saver.save().timeout(const Duration(seconds: 2));
      expect(saved, [2, 4]);
      expect(maximumExports, 1);
      expect(saver.busy, isFalse);
    });
  }
}

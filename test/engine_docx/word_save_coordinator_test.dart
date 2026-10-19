import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/engines/docx/src/persistence/word_snapshot_builder.dart';
import 'package:document_app/engines/docx/src/persistence/word_save_coordinator.dart';
import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';

class Snapshot implements WordSaveSnapshot {
  Snapshot(this.revision);
  @override
  final int revision;
}

void main() {
  testWidgets(
    'debounce and max wait use fake time; selection does not schedule export',
    (tester) async {
      final saved = <int>[];
      final saver = WordSaveCoordinator<Snapshot>(
        capture: (r) async => Snapshot(r),
        writeSource: (_) async {},
        writeDraft: (s) async {
          saved.add(s.revision);
        },
      );
      final web = OfflineWordController();
      web.contentChanges.addListener(saver.changed);
      web.receive('{"type":"selectionState","state":{"isBold":true}}');
      await tester.pump(const Duration(seconds: 16));
      expect(saved, isEmpty);
      web.receive('{"type":"changed","revision":1}');
      await tester.pump(const Duration(seconds: 1));
      web.receive('{"type":"changed","revision":2}');
      await tester.pump(const Duration(milliseconds: 1999));
      expect(saved, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(saved, [2]);
      for (var i = 0; i < 15; i++) {
        saver.changed();
        await tester.pump(const Duration(seconds: 1));
      }
      expect(saved.length, 2);
      expect(saved.last, 17);
      expect(saver.sourceRevision, 0);
      saver.dispose();
      web.dispose();
    },
  );

  testWidgets(
    'coalesces changes, prioritizes manual save and preserves newer dirty revision',
    (tester) async {
      final releaseDraft = Completer<void>(), releaseSource = Completer<void>();
      final events = <String>[];
      var active = 0, peak = 0;
      Future<void> write(String kind, Snapshot s, Future<void>? wait) async {
        active++;
        if (active > peak) peak = active;
        events.add('$kind:${s.revision}');
        await wait;
        active--;
      }

      final saver = WordSaveCoordinator<Snapshot>(
        capture: (r) async => Snapshot(r),
        writeDraft: (s) => write(
          'draft',
          s,
          releaseDraft.isCompleted ? null : releaseDraft.future,
        ),
        writeSource: (s) => write('source', s, releaseSource.future),
      );
      saver.changed();
      await tester.pump(const Duration(seconds: 2));
      saver.changed();
      final manual = saver.save();
      expect(identical(manual, saver.save()), isTrue);
      saver.changed();
      saver.changed();
      await tester.pump(const Duration(seconds: 15));
      releaseDraft.complete();
      await tester.pump();
      expect(events, ['draft:1', 'source:4']);
      saver.changed();
      releaseSource.complete();
      await manual;
      await tester.pump();
      expect(saver.sourceRevision, 4);
      expect(saver.revision, 5);
      expect(peak, 1);
      await tester.pump(const Duration(seconds: 2));
      expect(events.last, 'draft:5');
      saver.dispose();
    },
  );

  testWidgets('export failures and disk failures remain unsaved and retry', (
    tester,
  ) async {
    var failCapture = true, failWrite = true;
    final saver = WordSaveCoordinator<Snapshot>(
      capture: (r) async {
        if (failCapture) throw TimeoutException('export');
        return Snapshot(r);
      },
      writeDraft: (_) async {
        if (failWrite) throw StateError('disk');
      },
      writeSource: (_) async {},
    );
    saver.changed();
    await tester.pump(const Duration(seconds: 2));
    expect(saver.status, WordDraftStatus.failed);
    expect(saver.failurePhase, 'capture');
    expect(saver.draftRevision, 0);
    failCapture = false;
    await tester.pump(const Duration(seconds: 3));
    expect(saver.status, WordDraftStatus.failed);
    expect(saver.draftRevision, 0);
    expect(saver.failurePhase, 'draft');
    failWrite = false;
    // Second transient failure backs off from three to six seconds.
    await tester.pump(const Duration(seconds: 6));
    expect(saver.draftRevision, 1);
    expect(saver.failurePhase, isNull);
    expect(saver.sourceRevision, 0);
    saver.dispose();
  });

  testWidgets(
    'two sessions of one document share a single pipeline; Save As remains a copy',
    (tester) async {
      final gate = Completer<void>();
      final events = <String>[];
      final a = WordSaveCoordinator<Snapshot>(
        documentKey: 'same',
        capture: (r) async {
          events.add('capture A');
          await gate.future;
          return Snapshot(r);
        },
        writeDraft: (_) async {},
        writeSource: (_) async {},
      );
      final b = WordSaveCoordinator<Snapshot>(
        documentKey: 'same',
        capture: (r) async {
          events.add('capture B');
          return Snapshot(r);
        },
        writeDraft: (_) async {},
        writeSource: (_) async {},
      );
      a.changed();
      final save = a.save();
      await tester.pump();
      b.changed();
      final copy = b.exclusive((s) async => s.revision);
      await tester.pump();
      expect(events, ['capture A']);
      gate.complete();
      await save;
      expect(await copy, 1);
      expect(events, ['capture A', 'capture B']);
      expect(b.sourceRevision, 0);
      a.dispose();
      b.dispose();
    },
  );
  testWidgets(
    'deterministic snapshot failure waits for an edit or manual retry',
    (tester) async {
      var captures = 0, fail = true;
      final saver = WordSaveCoordinator<Snapshot>(
        capture: (revision) async {
          captures++;
          if (fail) {
            throw WordSnapshotFailure(
              'preservation',
              StateError('PRIVATE'),
              'frame',
            );
          }
          return Snapshot(revision);
        },
        writeDraft: (_) async {},
        writeSource: (_) async {},
      );
      saver.changed();
      await tester.pump(const Duration(seconds: 2));
      expect(captures, 1);
      expect(saver.draftRetryPaused, isTrue);
      await tester.pump(const Duration(minutes: 2));
      expect(captures, 1);
      await expectLater(saver.flushDraft(), throwsStateError);
      saver.changed();
      expect(saver.draftRetryPaused, isFalse);
      await tester.pump(const Duration(seconds: 2));
      expect(captures, 2);
      fail = false;
      await saver.save();
      expect(captures, 3);
      expect(saver.sourceRevision, 2);
      expect(saver.trace.toString(), isNot(contains('PRIVATE')));
      saver.dispose();
    },
  );

  testWidgets('pending typing after a long draft gets a quiet interval', (
    tester,
  ) async {
    var captures = 0;
    final release = Completer<void>();
    final saver = WordSaveCoordinator<Snapshot>(
      capture: (revision) async {
        captures++;
        if (captures == 1) await release.future;
        return Snapshot(revision);
      },
      writeDraft: (_) async {},
      writeSource: (_) async {},
    );
    saver.changed();
    await tester.pump(const Duration(seconds: 2));
    saver.changed();
    await tester.pump(const Duration(seconds: 15));
    release.complete();
    await tester.pump();
    expect(captures, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(captures, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(captures, 2);
    saver.dispose();
  });
  testWidgets(
    'a newer flush survives deterministic failure of the older capture',
    (tester) async {
      final first = Completer<Snapshot>();
      var captures = 0;
      final saver = WordSaveCoordinator<Snapshot>(
        capture: (revision) async {
          captures++;
          if (captures == 1) return first.future;
          return Snapshot(revision);
        },
        writeSource: (_) async {},
        writeDraft: (_) async {},
      );
      saver.changed();
      await tester.pump(const Duration(seconds: 2));
      saver.changed();
      final flushed = saver.flushDraft();
      first.completeError(
        WordSnapshotFailure('preservation', StateError('unsupported'), 'frame'),
      );
      await tester.pump();
      await flushed;
      expect(captures, 2);
      expect(saver.draftRevision, 2);
      saver.dispose();
    },
  );
}

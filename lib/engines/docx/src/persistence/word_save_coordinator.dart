import 'dart:async';
import 'package:flutter/foundation.dart';

import 'word_save_config.dart';
export 'word_save_config.dart';

/// One export/commit at a time. Automatic requests collapse into one pending
/// bit; explicit requests run first and capture after the preceding commit.
class WordSaveCoordinator<S extends WordSaveSnapshot> extends ChangeNotifier {
  WordSaveCoordinator({
    required this.capture,
    required this.writeDraft,
    required this.writeSource,
    this.config = const WordAutosaveConfig(),
    this.documentKey,
  });
  final Future<S> Function(int revision) capture;
  final Future<void> Function(S snapshot) writeDraft, writeSource;
  final WordAutosaveConfig config;
  final String? documentKey;
  static final _pipelines = <String, Future<void>>{};
  int revision = 0, sourceRevision = 0, draftRevision = 0;
  bool _running = false, _draftPending = false, _closed = false;
  Timer? _quiet, _maximum;
  final _manual = <({Future<void> Function() run, VoidCallback cancel})>[];
  final _draftWaiters = <Completer<void>>[];
  Future<void>? _queuedSource;
  Duration lastCaptureDuration = Duration.zero,
      lastCommitDuration = Duration.zero;
  WordDraftStatus status = WordDraftStatus.idle;
  bool get busy => _running;
  String phase = 'idle';

  /// Fixed stage names only; never include document content or file paths.
  String? failurePhase;

  void changed() {
    if (_closed) return;
    revision++;
    if (status == WordDraftStatus.saved) {
      status = WordDraftStatus.idle;
      notifyListeners();
    }
    _quiet?.cancel();
    _quiet = Timer(config.debounce, _requestDraft);
    _maximum ??= Timer(config.maxWait, _requestDraft);
  }

  void _cancelTimers() {
    _quiet?.cancel();
    _quiet = null;
    _maximum?.cancel();
    _maximum = null;
  }

  void _requestDraft() {
    _cancelTimers();
    if (_closed || revision <= draftRevision || revision <= sourceRevision) {
      return;
    }
    _draftPending = true;
    unawaited(_drain());
  }

  Future<void> flushDraft() {
    if (_closed || (revision <= draftRevision || revision <= sourceRevision)) {
      return Future.value();
    }
    final done = Completer<void>();
    _draftWaiters.add(done);
    _requestDraft();
    return done.future;
  }

  Future<void> save() {
    if (_queuedSource != null) return _queuedSource!;
    final done = Completer<void>();
    _queuedSource = done.future;
    _enqueue(() async {
      _queuedSource = null;
      final snapshot = await _capture();
      phase = 'source';
      final watch = Stopwatch()..start();
      await writeSource(snapshot);
      lastCommitDuration = watch.elapsed;
      failurePhase = null;
      sourceRevision = snapshot.revision;
      status = WordDraftStatus.idle;
      if (!_closed) notifyListeners();
    }).then(
      done.complete,
      onError: (Object error, StackTrace stack) {
        _queuedSource = null;
        done.completeError(error, stack);
      },
    );
    return done.future;
  }

  Future<S> _capture() async {
    phase = 'capture';
    final watch = Stopwatch()..start();
    final snapshot = await capture(revision);
    lastCaptureDuration = watch.elapsed;
    return snapshot;
  }

  Future<T> exclusive<T>(Future<T> Function(S snapshot) action) {
    return _enqueue(() async => action(await _capture()));
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    if (_closed) return Future.error(StateError('Closed Word session'));
    final done = Completer<T>();
    // Capture when this task starts, not while an older export is in flight.
    _manual.add((
      run: () async {
        try {
          done.complete(await action());
        } catch (error, stack) {
          failurePhase = phase;
          done.completeError(error, stack);
        }
      },
      cancel: () => done.completeError(StateError('Closed Word session')),
    ));
    unawaited(_drain());
    return done.future;
  }

  Future<void> _drain() async {
    if (_running || _closed) return;
    _running = true;
    phase = 'waiting';
    final key = documentKey;
    final previous = key == null ? null : _pipelines[key];
    final gate = Completer<void>();
    if (key != null) _pipelines[key] = gate.future;
    try {
      await previous;
      while (!_closed && (_manual.isNotEmpty || _draftPending)) {
        if (_manual.isNotEmpty) {
          await _manual.removeAt(0).run();
          continue;
        }
        _draftPending = false;
        final waiters = List<Completer<void>>.of(_draftWaiters);
        _draftWaiters.clear();
        try {
          if (revision > sourceRevision && revision > draftRevision) {
            status = WordDraftStatus.saving;
            notifyListeners();
            final snapshot = await _capture();
            phase = 'draft';
            final watch = Stopwatch()..start();
            await writeDraft(snapshot);
            lastCommitDuration = watch.elapsed;
            failurePhase = null;
            draftRevision = snapshot.revision;
            status = WordDraftStatus.saved;
          }
          for (final w in waiters) {
            w.complete();
          }
        } catch (error, stack) {
          failurePhase = phase;
          status = WordDraftStatus.failed;
          for (final w in waiters) {
            w.completeError(error, stack);
          }
          // Retry, including transient IME composition, without a tight loop.
          _quiet?.cancel();
          if (!_closed) _quiet = Timer(config.retry, _requestDraft);
        }
        if (!_closed) notifyListeners();
      }
    } finally {
      _running = false;
      phase = 'idle';
      gate.complete();
      if (key != null && identical(_pipelines[key], gate.future)) {
        _pipelines.remove(key);
      }
    }
  }

  /// Explicit discard cancels pending drafts and waits for the current write
  /// before the caller deletes the sidecar. A late write cannot resurrect it.
  Future<void> settle() async {
    _cancelTimers();
    _draftPending = false;
    await _enqueue(() async {});
    _cancelTimers();
    _draftPending = false;
  }

  @override
  void dispose() {
    _closed = true;
    for (final task in _manual) {
      task.cancel();
    }
    _manual.clear();
    _cancelTimers();
    for (final w in _draftWaiters) {
      w.completeError(StateError('Closed Word session'));
    }
    _draftWaiters.clear();
    super.dispose();
  }
}

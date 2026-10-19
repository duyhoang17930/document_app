import 'dart:async';
import 'package:flutter/foundation.dart';

import 'word_save_config.dart';
import 'word_snapshot_builder.dart';
import 'dart:convert';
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
  String _phase = 'idle';
  String get phase => _phase;
  final String sessionId = 'save-${DateTime.now().microsecondsSinceEpoch}';
  int attemptId = 0, lastSnapshotRevision = 0;
  final _watch = Stopwatch()..start();
  int _phaseStarted = 0;
  final List<Map<String, Object>> trace = [];
  Object? lastError;
  StackTrace? lastStack;
  int? _blockedDraftRevision;
  int _retryCount = 0;
  set phase(String next) {
    if (next == _phase) return;
    record('phase-end', {
      'durationMs': _watch.elapsedMilliseconds - _phaseStarted,
    });
    _phase = next;
    _phaseStarted = _watch.elapsedMilliseconds;
    record('phase-start');
  }

  void record(String event, [Map<String, Object> fields = const {}]) {
    final entry = <String, Object>{
      'sessionId': sessionId,
      'attemptId': attemptId,
      'requestedRevision': revision,
      'snapshotRevision': lastSnapshotRevision,
      'sourceRevision': sourceRevision,
      'draftRevision': draftRevision,
      'phase': _phase,
      'elapsedMs': _watch.elapsedMilliseconds,
      'event': event,
      ...fields,
    };
    trace.add(Map.unmodifiable(entry));
    if (trace.length > 128) trace.removeAt(0);
    if (kDebugMode) debugPrint('[WordSave] ${jsonEncode(entry)}');
  }

  void _failed(Object error, StackTrace stack) {
    lastError = error; // Original object/stack retained locally, never printed.
    lastStack = stack;
    if (error is WordSnapshotFailure) failurePhase = error.phase;
    record('error', {
      'errorType': error.runtimeType.toString(),
      'frames': stack
          .toString()
          .split('\n')
          .map(
            (line) => RegExp(r'^#\d+\s+([^\s(]+)').firstMatch(line)?.group(1),
          )
          .whereType<String>()
          .take(10)
          .join(' > '),
      if (error is WordSnapshotFailure) 'workerPhase': error.phase,
      if (error is WordSnapshotFailure && error.failureCode != null)
        'failureCode': error.failureCode!,
      if (error is WordSnapshotFailure && error.preservationFailure != null)
        ...error.preservationFailure!.diagnostic,
    });
  }

  /// Fixed stage names only; never include document content or file paths.
  String? failurePhase;
  String? get failureCode => lastError is WordSnapshotFailure
      ? (lastError as WordSnapshotFailure).failureCode
      : null;
  String? get failureDetail => failurePhase == null
      ? null
      : [failurePhase!, if (failureCode != null) failureCode!].join('/');
  bool get draftRetryPaused =>
      status == WordDraftStatus.failed && _blockedDraftRevision == revision;

  Map<String, Object> get failureDiagnostic => {
    'sessionId': sessionId,
    'saveAttemptId': attemptId,
    'snapshotRevision': lastSnapshotRevision,
    if (failurePhase != null) 'phase': failurePhase!,
    if (failureCode != null) 'failureCode': failureCode!,
    if (lastError != null) 'errorType': lastError.runtimeType.toString(),
    if (lastError is WordSnapshotFailure &&
        (lastError as WordSnapshotFailure).preservationFailure != null)
      ...(lastError as WordSnapshotFailure).preservationFailure!.diagnostic,
    'automaticRetriesPaused': draftRetryPaused,
  };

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
    if (_closed ||
        revision <= draftRevision ||
        revision <= sourceRevision ||
        revision == _blockedDraftRevision) {
      return;
    }
    _draftPending = true;
    unawaited(_drain());
  }

  Future<void> flushDraft() {
    if (revision == _blockedDraftRevision && lastError != null) {
      return Future.error(lastError!, lastStack);
    }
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
      attemptId++;
      record('start', {'operation': 'save'});
      final snapshot = await _capture();
      phase = 'source';
      final watch = Stopwatch()..start();
      await writeSource(snapshot);
      lastCommitDuration = watch.elapsed;
      failurePhase = null;
      sourceRevision = snapshot.revision;
      _blockedDraftRevision = null;
      _retryCount = 0;
      record('committed', {'committedRevision': snapshot.revision});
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
    lastSnapshotRevision = snapshot.revision;
    lastCaptureDuration = watch.elapsed;
    return snapshot;
  }

  Future<T> exclusive<T>(Future<T> Function(S snapshot) action) {
    return _enqueue(() async {
      attemptId++;
      record('start', {'operation': 'snapshot'});
      return action(await _capture());
    });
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
          _failed(error, stack);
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
        final attemptedRevision = revision;
        try {
          if (revision > sourceRevision && revision > draftRevision) {
            attemptId++;
            record('start', {'operation': 'draft'});
            status = WordDraftStatus.saving;
            notifyListeners();
            final snapshot = await _capture();
            phase = 'draft';
            final watch = Stopwatch()..start();
            await writeDraft(snapshot);
            lastCommitDuration = watch.elapsed;
            failurePhase = null;
            draftRevision = snapshot.revision;
            _retryCount = 0;
            _blockedDraftRevision = null;
            status = WordDraftStatus.saved;
            if (_draftPending && _draftWaiters.isEmpty && _manual.isEmpty) {
              // An edit arriving during an expensive capture is not a reason
              // for an immediate second full export while typing continues.
              _draftPending = false;
              _cancelTimers();
              _quiet = Timer(config.debounce, _requestDraft);
              _maximum = Timer(config.maxWait, _requestDraft);
            }
          }
          for (final w in waiters) {
            w.complete();
          }
        } catch (error, stack) {
          failurePhase = phase;
          _failed(error, stack);
          status = WordDraftStatus.failed;
          for (final w in waiters) {
            w.completeError(error, stack);
          }
          // Retry, including transient IME composition, without a tight loop.
          _quiet?.cancel();
          if (error is WordSnapshotFailure && error.deterministic) {
            _blockedDraftRevision = attemptedRevision;
            _draftPending = false;
            if (revision > attemptedRevision && !_closed) {
              if (_draftWaiters.isNotEmpty) {
                // A flush for a newer revision must not inherit the old error.
                _draftPending = true;
              } else {
                _quiet = Timer(config.debounce, _requestDraft);
                _maximum ??= Timer(config.maxWait, _requestDraft);
              }
            } else {
              for (final waiter in _draftWaiters) {
                waiter.completeError(error, stack);
              }
              _draftWaiters.clear();
            }
            // Same revision waits for an edit/manual retry; newer work survives.
          } else if (!_closed) {
            final factor = 1 << (_retryCount++).clamp(0, 4);
            _quiet = Timer(config.retry * factor, _requestDraft);
          }
        }
        if (!_closed) notifyListeners();
      }
    } finally {
      _running = false;
      record('released', {'busy': false});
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

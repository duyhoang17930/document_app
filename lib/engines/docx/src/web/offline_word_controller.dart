import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

class WordExport {
  const WordExport(this.bytes, this.revision);
  final Uint8List bytes;
  final int revision;
}

/// Transport contract between the bundled DOCX engine and native file storage.
class OfflineWordController extends ChangeNotifier {
  Future<void> Function(String)? _execute;
  Completer<WordExport>? _export;
  final List<String> _chunks = [];
  int _requestId = 0;
  int _revision = 0;
  int _savedRevision = 0;
  bool ready = false;
  String? error;
  bool get isDirty => _revision != _savedRevision;

  void attach(Future<void> Function(String) execute) => _execute = execute;

  void receive(String message) {
    final wasReady = ready;
    final wasDirty = isDirty;
    final previousError = error;
    try {
      final data = jsonDecode(message) as Map<String, dynamic>;
      switch (data['type']) {
        case 'ready':
          ready = true;
          error = null;
        case 'changed':
          _revision = data['revision'] as int;
        case 'error':
          error = data['message'] as String? ?? 'Could not open Word document.';
        case 'exportChunk':
          if (data['id'] == _requestId && _export != null) {
            _chunks.add(data['content'] as String);
          }
          return;
        case 'exportDone':
          if (data['id'] == _requestId && _export != null) {
            _export!.complete(
              WordExport(base64Decode(_chunks.join()), data['revision'] as int),
            );
            _export = null;
            _chunks.clear();
          }
          return;
        case 'exportError':
          if (data['id'] == _requestId && _export != null) {
            _export!.completeError(StateError(data['message'] as String));
            _export = null;
            _chunks.clear();
          }
          return;
      }
      // Keep the revision current synchronously for export/save, but rebuild
      // Flutter only when visible state changes, not on every keystroke.
      if (ready != wasReady ||
          isDirty != wasDirty ||
          error != previousError) {
        notifyListeners();
      }
    } catch (exception) {
      error = 'Invalid response from Word editor: $exception';
      notifyListeners();
    }
  }

  Future<WordExport> exportDocument() async {
    if (!ready || _execute == null) {
      throw StateError('Word editor is not ready.');
    }
    if (_export != null) throw StateError('An export is already running.');
    final pending = Completer<WordExport>();
    _export = pending;
    _chunks.clear();
    final id = ++_requestId;
    // Attach the timeout/error listener before JavaScript can respond.
    final result = pending.future.timeout(const Duration(seconds: 60));
    try {
      final execution = Future<void>.microtask(
        () => _execute!('window.wordEditor.exportDocument($id)'),
      );
      final outcomes = await Future.wait<dynamic>([result, execution], eagerError: true);
      return outcomes.first as WordExport;
    } finally {
      if (identical(_export, pending)) _export = null;
      _chunks.clear();
    }
  }

  void markSaved(int revision) {
    final wasDirty = isDirty;
    _savedRevision = revision;
    if (isDirty != wasDirty) notifyListeners();
  }

  @override
  void dispose() {
    _execute = null;
    if (_export != null) {
      _export!.completeError(StateError('Word editor was closed.'));
      _export = null;
    }
    super.dispose();
  }
}

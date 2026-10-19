part of 'offline_word_controller.dart';

extension _ExportDiagnostics on OfflineWordController {
  // Bounded, content-free trace. Never log exception messages, JS source,
  // document bytes/text, URLs, file paths or relationship/attribute values.
  void _traceExport(String state, {Object? exception}) {
    if (state != 'failed' && state != 'released') _exportPhase = state;
    final entry = <String, Object>{
      'requestId': _requestId,
      'elapsedMs': _exportWatch?.elapsedMilliseconds ?? 0,
      'state': state,
      'phase': _exportPhase,
      'revision': revision,
      if (_editorSnapshotRevision != null)
        'editorSnapshotRevision': _editorSnapshotRevision!,
      'chunks': _chunkCount,
      'bytes': _receivedBytes,
      'sessionId': diagnosticSession,
      'jsPending': _jsPendingId != null,
      'locked': _processingExport,
      if (exception != null) 'exceptionType': exception.runtimeType.toString(),
      if (exception is WordSnapshotFailure && exception.failureCode != null)
        'failureCode': exception.failureCode!,
      if (exception is WordSnapshotFailure &&
          exception.preservationFailure != null)
        ...exception.preservationFailure!.diagnostic,
    };
    _exportTrace.add(Map.unmodifiable(entry));
    if (_exportTrace.length > 64) _exportTrace.removeAt(0);
    if (kDebugMode) debugPrint('[WordExport] ${jsonEncode(entry)}');
  }
}

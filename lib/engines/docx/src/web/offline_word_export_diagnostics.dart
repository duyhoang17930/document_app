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
      'chunks': _chunks.length,
      'locked': _processingExport,
      if (exception != null) 'exceptionType': exception.runtimeType.toString(),
    };
    _exportTrace.add(Map.unmodifiable(entry));
    if (_exportTrace.length > 64) _exportTrace.removeAt(0);
    if (kDebugMode) debugPrint('[WordExport] ${jsonEncode(entry)}');
  }
}

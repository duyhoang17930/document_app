part of 'offline_word_controller.dart';

extension OfflineWordReview on OfflineWordController {
  Future<bool> reviewAction(
    String action, [
    Map<String, Object?> payload = const {},
  ]) async {
    if (_disposed || !ready || _execute == null || _processingExport) {
      throw StateError('reviewNotReady');
    }
    final id = ++_reviewRequestId;
    final pending = Completer<bool>();
    final execute = _execute!;
    _reviewRequests[id] = pending;
    try {
      final results = await Future.wait<dynamic>([
        pending.future.timeout(const Duration(seconds: 15)),
        Future<void>.microtask(() {
          if (_disposed) throw StateError('Word editor was closed.');
          return execute(
            'window.wordEditor.reviewAction($id,${jsonEncode(action)},${jsonEncode(payload)})',
          );
        }),
      ], eagerError: true);
      final success = results.first as bool;
      if (success && action == 'tracking') {
        _reviewTrackingOverride = payload['enabled'] as bool;
      }
      return success;
    } finally {
      _reviewRequests.remove(id);
    }
  }
}

Uint8List _persistReviewTracking((Uint8List, bool) input) {
  final document = DocxDocument(OoxmlPackage.open(input.$1));
  document.setTrackChanges(input.$2);
  return document.package.encode();
}

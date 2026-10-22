part of 'offline_word_controller.dart';

extension OfflineWordReview on OfflineWordController {
  Future<bool> reviewAction(
    String action, [
    Map<String, Object?> payload = const {},
  ]) async {
    if (_disposed || !ready || _execute == null || isExporting) {
      throw StateError('reviewNotReady');
    }
    if (!canEdit &&
        !const {
          'refresh',
          'showChanges',
          'markupMode',
          'selectChange',
          'selectComment',
        }.contains(action)) {
      return false;
    }
    final epoch = _editEpoch;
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
            'window.wordEditor.reviewAction($id,${jsonEncode(action)},${jsonEncode(payload)},$epoch)',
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

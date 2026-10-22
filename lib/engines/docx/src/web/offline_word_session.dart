part of 'offline_word_controller.dart';

extension OfflineWordSession on OfflineWordController {
  Future<bool> setEditing(bool value) async {
    if (_disposed || !ready || _execute == null || _modeChanging || isExporting) {
      return false;
    }
    final id = ++_modeId;
    final epoch = ++_editEpoch;
    final pending = Completer<bool>();
    _modeRequests[id] = pending;
    _modeChanging = true;
    _notifySession();
    try {
      final results = await Future.wait<dynamic>([
        pending.future.timeout(const Duration(seconds: 5)),
        _execute!('window.wordEditor.setEditing($id,$value,$epoch)'),
      ], eagerError: true);
      if (results.first != true || _disposed) return false;
      _editing = value;
      _modeCertain = true;
      return true;
    } catch (_) {
      // If an acknowledgement is lost, fail closed until JS confirms viewing.
      _modeCertain = false;
      _editing = false;
      final rollback = ++_editEpoch;
      unawaited(
        _execute
            ?.call('window.wordEditor.setEditing(0,false,$rollback)')
            .catchError((Object _) {}),
      );
      return false;
    } finally {
      _modeRequests.remove(id);
      _modeChanging = false;
      if (!_disposed) _notifySession();
    }
  }

  void _editCommand(String name, [List<Object?> args = const []]) {
    if (!canEdit) return;
    unawaited(
      _execute?.call(
        'window.wordEditor.mutate($_editEpoch,${jsonEncode(name)},${jsonEncode(args)})',
      ),
    );
  }

  Future<({int count, int index})> findText(
    String query, [
    int index = 0,
  ]) async {
    if (_disposed || !ready || _execute == null) return (count: 0, index: -1);
    final id = ++_searchId;
    final pending = Completer<({int count, int index})>();
    _searchRequests[id] = pending;
    try {
      final results = await Future.wait<dynamic>([
        pending.future.timeout(const Duration(seconds: 5)),
        _execute!(
          'window.wordEditor.findText($id,${jsonEncode(query)},$index)',
        ),
      ], eagerError: true);
      return results.first as ({int count, int index});
    } finally {
      _searchRequests.remove(id);
    }
  }
}

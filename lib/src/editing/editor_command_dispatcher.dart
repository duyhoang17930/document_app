import 'editor_action.dart';

enum EditorCommandResult { applied, canceled, needsInput, unsupported, failed }

class EditorCommandDispatcher {
  const EditorCommandDispatcher(this.handlers);
  final Map<EditorAction, Future<EditorCommandResult> Function()> handlers;

  Future<EditorCommandResult> dispatch(EditorAction action) async {
    final handler = handlers[action];
    if (handler == null) return EditorCommandResult.unsupported;
    try {
      return await handler();
    } catch (_) {
      return EditorCommandResult.failed;
    }
  }
}

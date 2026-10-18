import 'package:document_app/src/editing/editor_action.dart';
import 'package:document_app/src/editing/editor_command_dispatcher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'dispatch distinguishes applied, input, unsupported and failure',
    () async {
      final dispatcher = EditorCommandDispatcher({
        EditorAction.bold: () async => EditorCommandResult.applied,
        EditorAction.text: () async => EditorCommandResult.needsInput,
        EditorAction.image: () async => throw StateError('fixture'),
      });
      expect(
        await dispatcher.dispatch(EditorAction.bold),
        EditorCommandResult.applied,
      );
      expect(
        await dispatcher.dispatch(EditorAction.text),
        EditorCommandResult.needsInput,
      );
      expect(
        await dispatcher.dispatch(EditorAction.image),
        EditorCommandResult.failed,
      );
      expect(
        await dispatcher.dispatch(EditorAction.copy),
        EditorCommandResult.unsupported,
      );
    },
  );
}

import 'package:document_app/core/document_app_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('saving an earlier checkpoint does not mark a later edit saved', () {
    final history = CommandHistory();
    final command = CallbackEditCommand(onApply: () {}, onUndo: () {});
    history.execute(command);
    final checkpoint = history.stateId;
    history.execute(command);
    history.markSaved(checkpoint);
    expect(history.isModified, isTrue);
    history.undo();
    expect(history.isModified, isFalse);
  });
  test('saved checkpoint follows undo redo and divergent edits', () {
    final history = CommandHistory();
    final command = CallbackEditCommand(onApply: () {}, onUndo: () {});
    expect(history.isModified, isFalse);
    history.execute(command);
    history.markSaved();
    history.execute(command);
    expect(history.isModified, isTrue);
    history.undo();
    expect(history.isModified, isFalse);
    history.undo();
    expect(history.isModified, isTrue);
    history.redo();
    expect(history.isModified, isFalse);
    history.undo();
    history.execute(command);
    expect(history.isModified, isTrue);
  });
  test('executes, undoes, and redoes commands in order', () {
    final values = <int>[];
    final history = CommandHistory();

    history.execute(
      CallbackEditCommand(
        onApply: () => values.add(1),
        onUndo: () => values.removeLast(),
      ),
    );

    expect(values, [1]);
    expect(history.undo(), isTrue);
    expect(values, isEmpty);
    expect(history.redo(), isTrue);
    expect(values, [1]);
  });

  test('a new command clears the redo stack', () {
    final history = CommandHistory();
    var value = 0;

    CallbackEditCommand command(int next) => CallbackEditCommand(
      onApply: () => value = next,
      onUndo: () => value = 0,
    );

    history.execute(command(1));
    expect(history.undo(), isTrue);
    history.execute(command(2));

    expect(history.canRedo, isFalse);
    expect(value, 2);
  });
}

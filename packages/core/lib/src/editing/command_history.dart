import 'edit_command.dart';

class CommandHistory {
  final List<EditCommand> _undoStack = <EditCommand>[];
  final List<EditCommand> _redoStack = <EditCommand>[];

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;

  void execute(EditCommand command) {
    command.apply();
    _undoStack.add(command);
    _redoStack.clear();
  }

  bool undo() {
    if (_undoStack.isEmpty) return false;
    final command = _undoStack.removeLast();
    command.undo();
    _redoStack.add(command);
    return true;
  }

  bool redo() {
    if (_redoStack.isEmpty) return false;
    final command = _redoStack.removeLast();
    command.apply();
    _undoStack.add(command);
    return true;
  }

  void clear() {
    _undoStack.clear();
    _redoStack.clear();
  }
}

import 'edit_command.dart';

class CommandHistory {
  final List<({EditCommand command, int before, int after})> _undoStack = [];
  final List<({EditCommand command, int before, int after})> _redoStack = [];
  int _state = 0;
  int _savedState = 0;
  int _nextState = 0;
  bool get isModified => _state != _savedState;
  int get stateId => _state;
  void markSaved([int? state]) => _savedState = state ?? _state;

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;

  void execute(EditCommand command) {
    command.apply();
    recordApplied(command);
  }

  /// Records a mutation that has already been applied by its model.
  void recordApplied(EditCommand command) {
    _undoStack.add((command: command, before: _state, after: ++_nextState));
    _state = _nextState;
    _redoStack.clear();
  }

  bool undo() {
    if (_undoStack.isEmpty) return false;
    final command = _undoStack.removeLast();
    command.command.undo();
    _state = command.before;
    _redoStack.add(command);
    return true;
  }

  bool redo() {
    if (_redoStack.isEmpty) return false;
    final command = _redoStack.removeLast();
    command.command.apply();
    _state = command.after;
    _undoStack.add(command);
    return true;
  }

  void clear() {
    _undoStack.clear();
    _redoStack.clear();
    _state = ++_nextState;
    _savedState = _state;
  }
}

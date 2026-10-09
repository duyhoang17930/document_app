abstract interface class EditCommand {
  const EditCommand();

  void apply();

  void undo();
}

final class CallbackEditCommand implements EditCommand {
  const CallbackEditCommand({required this.onApply, required this.onUndo});

  final void Function() onApply;
  final void Function() onUndo;

  @override
  void apply() => onApply();

  @override
  void undo() => onUndo();
}

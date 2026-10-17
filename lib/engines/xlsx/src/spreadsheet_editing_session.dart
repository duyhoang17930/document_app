import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'spreadsheet_document.dart';

/// One draft shared by the selected cell and formula bar. Keystrokes never
/// mutate the workbook or its history, and composing ranges stay in the IME.
class SpreadsheetEditingSession extends ChangeNotifier {
  SpreadsheetEditingSession(this.document, {this.onEdit}) {
    _loadSelection();
    controller.addListener(_textChanged);
  }
  final SpreadsheetDocument document;
  final ValueChanged<EditCommand>? onEdit;
  final TextEditingController controller = TextEditingController();
  String address = 'A1';
  String? _draftSheet;
  String _original = '';
  bool _loading = false;
  bool _lastDirty = false;
  bool isEditing = false;
  bool get hasDraftChanges => isEditing && controller.text != _original;

  String _cellInput() {
    final cell = document.readCell(address);
    return cell.formula == null ? cell.value ?? '' : '=${cell.formula}';
  }

  void _loadSelection() {
    _loading = true;
    _original = _cellInput();
    controller.value = TextEditingValue(
      text: _original,
      selection: TextSelection.collapsed(offset: _original.length),
    );
    _loading = false;
    _lastDirty = false;
  }

  void _textChanged() {
    if (_loading) return;
    final started = !isEditing;
    if (started) {
      isEditing = true;
      _draftSheet = document.sheetPart;
    }
    if (started || _lastDirty != hasDraftChanges) {
      _lastDirty = hasDraftChanges;
      notifyListeners();
    }
  }

  void begin([String? target]) {
    if (target != null && target != address) select(target);
    if (isEditing) return;
    _draftSheet = document.sheetPart;
    isEditing = true;
    notifyListeners();
  }

  void select(String target) {
    if (target == address && _draftSheet == document.sheetPart) return;
    commit();
    address = target;
    _loadSelection();
    notifyListeners();
  }

  void selectSheet(String part) {
    commit();
    document.selectSheet(part);
    address = 'A1';
    _draftSheet = null;
    _loadSelection();
    notifyListeners();
  }

  void commit() {
    if (!isEditing) return;
    if (hasDraftChanges) {
      final selectedSheet = document.sheetPart;
      document.selectSheet(_draftSheet!);
      try {
        final edit = document.editCell(address, controller.text);
        if (edit != null) onEdit?.call(edit);
      } finally {
        document.selectSheet(selectedSheet);
      }
    }
    isEditing = false;
    _draftSheet = null;
    _loadSelection();
    notifyListeners();
  }

  void cancel() {
    isEditing = false;
    _draftSheet = null;
    _loadSelection();
    notifyListeners();
  }

  /// Called after an external undo/redo or toolbar mutation, never while typing.
  void refresh() {
    if (isEditing) return;
    _loadSelection();
    notifyListeners();
  }

  Future<Uint8List> recoveryBytes() => compute(_buildRecovery, (
    document.package,
    hasDraftChanges ? _draftSheet! : document.sheetPart,
    hasDraftChanges ? address : null,
    controller.text,
  ));

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }
}

Uint8List _buildRecovery((OoxmlPackage, String, String?, String) input) {
  final model = SpreadsheetDocument(input.$1, sheetPart: input.$2);
  if (input.$3 != null) model.editCell(input.$3!, input.$4);
  return model.snapshot();
}

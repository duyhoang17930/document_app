import '../../../src/l10n/app_localizations.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';

import 'spreadsheet_document.dart';

final class XlsxEngine implements DocumentEngine<SpreadsheetDocument> {
  const XlsxEngine();

  @override
  DocumentFileType get fileType => DocumentFileType.xlsx;

  @override
  Future<SpreadsheetDocument> open(Uri source, {String? password}) async {
    if (source.scheme != 'file') {
      throw const UnsupportedFileFailure('non-file XLSX source');
    }
    return compute(
      _decodeSpreadsheet,
      await File(source.toFilePath()).readAsBytes(),
    );
  }

  @override
  Widget buildViewer(SpreadsheetDocument model) =>
      SpreadsheetGrid(document: model);

  @override
  void perform(EditCommand command, SpreadsheetDocument model) =>
      command.apply();

  @override
  Future<void> save(SpreadsheetDocument model, Uri target) async {
    if (target.scheme != 'file') {
      throw const UnsupportedFileFailure('non-file XLSX target');
    }
    final bytes = model.package.encode();
    XlsxPackageValidator.validate(OoxmlPackage.open(bytes));
    await const AtomicFileWriter().write(File(target.toFilePath()), bytes);
  }

  @override
  Future<Uri> export(SpreadsheetDocument model, String format) {
    throw UnsupportedFileFailure(format);
  }
}

/// Performs a lightweight structural validation after edits and before the
/// atomic write. The package remains patch-based, so unknown binary parts and
/// relationships are still preserved rather than reconstructed.
final class XlsxPackageValidator {
  const XlsxPackageValidator._();

  static void validate(OoxmlPackage package) {
    final worksheetParts = package.partNames.where(
      (name) => name.startsWith('xl/worksheets/') && name.endsWith('.xml'),
    );
    if (worksheetParts.isEmpty) throw const CorruptFileFailure();

    for (final name in package.partNames) {
      final isXml = name.endsWith('.xml') || name.endsWith('.rels');
      if (!isXml) continue;
      try {
        package.readXml(name);
      } on Object {
        throw const CorruptFileFailure();
      }
    }
  }
}

/// Virtualized spreadsheet surface. Rows are built only when they enter the
/// viewport, so a 10,000 × 50 sheet does not create half a million widgets.
class SpreadsheetGrid extends StatefulWidget {
  const SpreadsheetGrid({
    required this.document,
    this.onEdit,
    this.onSelectionChanged,
    super.key,
  });

  final SpreadsheetDocument document;
  final void Function(Uint8List before, Uint8List after)? onEdit;
  final ValueChanged<String>? onSelectionChanged;

  @override
  State<SpreadsheetGrid> createState() => _SpreadsheetGridState();
}

class _SpreadsheetGridState extends State<SpreadsheetGrid> {
  final Map<String, TextEditingController> _controllers = {};
  final TextEditingController _formulaController = TextEditingController();
  final ScrollController _horizontalController = ScrollController();
  String _activeAddress = 'A1';
  String _selectionRange = 'A1';
  bool _syncingFormula = false;

  static const _columnCount = 50;
  static const _rowCount = 10000;
  static const _rowHeaderWidth = 54.0;

  @override
  void initState() {
    super.initState();
    _syncFormulaBar();
    _horizontalController.addListener(_scrollColumns);
    _formulaController.addListener(_formulaChanged);
  }

  @override
  void didUpdateWidget(covariant SpreadsheetGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncControllers();
  }

  @override
  void dispose() {
    _formulaController
      ..removeListener(_formulaChanged)
      ..dispose();
    _horizontalController.dispose();
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _scrollColumns() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final sheets = widget.document.sheets;
    return Column(
      children: [
        TextField(
          controller: _formulaController,
          decoration: InputDecoration(
            prefixIcon: Padding(padding: EdgeInsets.all(12), child: Text('fx')),
            hintText: AppLocalizations.of(context).uiFormulaOrValue,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Scrollbar(
            controller: _horizontalController,
            thumbVisibility: true,
            notificationPredicate: (notification) =>
                notification.metrics.axis == Axis.horizontal,
            child: SingleChildScrollView(
              controller: _horizontalController,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width:
                    _rowHeaderWidth +
                    List<double>.generate(
                      _columnCount,
                      (index) =>
                          widget.document.columnWidth(_columnName(index)),
                    ).fold<double>(0, (sum, width) => sum + width),
                child: Column(
                  children: [
                    _headerRow(context),
                    Expanded(
                      child: ListView.builder(
                        itemCount: _rowCount,
                        itemBuilder: (context, index) =>
                            _row(context, index + 1),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        _sheetBar(context, sheets),
      ],
    );
  }

  Widget _headerRow(BuildContext context) => Row(
    children: [
      _headerCell(context, '', _rowHeaderWidth, 30),
      for (var column = 0; column < _columnCount; column++)
        _headerCell(
          context,
          _columnName(column),
          widget.document.columnWidth(_columnName(column)),
          30,
        ),
    ],
  );

  Widget _row(BuildContext context, int row) {
    final height = widget.document
        .rowHeight(row)
        .clamp(48 * MediaQuery.textScalerOf(context).scale(1), double.infinity);
    final scroll = _horizontalController.hasClients
        ? _horizontalController.offset
        : 0.0;
    final viewport =
        _horizontalController.hasClients &&
            _horizontalController.position.hasViewportDimension
        ? _horizontalController.position.viewportDimension
        : MediaQuery.sizeOf(context).width;
    var left = _rowHeaderWidth;
    final cells = <Widget>[
      _headerCell(context, '$row', _rowHeaderWidth, height),
    ];
    for (var column = 0; column < _columnCount; column++) {
      final name = _columnName(column);
      final width = widget.document.columnWidth(name);
      final visible =
          left + width >= scroll - width && left <= scroll + viewport + width;
      cells.add(
        visible
            ? _cell(context, '$name$row', height)
            : SizedBox(width: width, height: height),
      );
      left += width;
    }
    return Row(children: cells);
  }

  Widget _headerCell(
    BuildContext context,
    String text,
    double width,
    double height,
  ) => Container(
    width: width,
    height: height,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: Text(text),
  );

  Widget _cell(BuildContext context, String address, double rowHeight) {
    final controller = _controllerFor(address);
    final selected = _containsAddress(_selectionRange, address);
    final style = widget.document.styleFor(address);
    final column = RegExp(r'^[A-Z]+').firstMatch(address)?.group(0) ?? 'A';
    return Semantics(
      label: address,
      selected: selected,
      child: Container(
        width: widget.document.columnWidth(column),
        height: rowHeight,
        decoration: BoxDecoration(
          color: selected
              ? Theme.of(context).colorScheme.primaryContainer
              : _colorFromExcel(style.fillColor) ??
                    Theme.of(context).colorScheme.surface,
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: TextField(
          controller: controller,
          textAlign: switch (style.horizontalAlignment) {
            'center' => TextAlign.center,
            'right' => TextAlign.right,
            _ => TextAlign.left,
          },
          textAlignVertical: switch (style.verticalAlignment) {
            'center' => TextAlignVertical.center,
            'bottom' => TextAlignVertical.bottom,
            _ => TextAlignVertical.top,
          },
          maxLines: style.wrapText ? 3 : 1,
          style: TextStyle(
            color: _colorFromExcel(style.fontColor),
            fontSize: style.fontSize,
            fontWeight: style.bold ? FontWeight.bold : null,
            fontStyle: style.italic ? FontStyle.italic : null,
            decoration: TextDecoration.combine([
              if (style.underline) TextDecoration.underline,
              if (style.strikeThrough) TextDecoration.lineThrough,
            ]),
          ),
          onTap: () => _select(
            address,
            extend: HardwareKeyboard.instance.logicalKeysPressed.any(
              (key) =>
                  key == LogicalKeyboardKey.shiftLeft ||
                  key == LogicalKeyboardKey.shiftRight,
            ),
          ),
          onChanged: (value) => _setValue(address, value),
          decoration: InputDecoration(
            border: InputBorder.none,
            isDense: true,
            contentPadding: EdgeInsets.zero,
          ),
        ),
      ),
    );
  }

  Widget _sheetBar(BuildContext context, List<SpreadsheetSheet> sheets) => Row(
    children: [
      IconButton(
        onPressed: () => _mutate(() => widget.document.addSheet()),
        icon: const Icon(Icons.add),
        tooltip: AppLocalizations.of(context).uiAddSheet,
      ),
      Expanded(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final sheet in sheets)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: GestureDetector(
                    onLongPress: () => _sheetMenu(sheet),
                    child: ChoiceChip(
                      label: Text(sheet.name),
                      selected: widget.document.sheetPart == sheet.part,
                      onSelected: (_) {
                        widget.document.selectSheet(sheet.part);
                        _syncControllers();
                        setState(_syncFormulaBar);
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      TextButton(
        onPressed: () => _setValue(_activeAddress, '=SUM(B1:F1)'),
        child: const Text('SUM'),
      ),
    ],
  );

  Future<void> _sheetMenu(SpreadsheetSheet sheet) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(AppLocalizations.of(context).uiRenameSheet),
              onTap: () => Navigator.pop(context, 'rename'),
            ),
            ListTile(
              leading: const Icon(Icons.arrow_back),
              title: Text(AppLocalizations.of(context).uiMoveLeft),
              onTap: () => Navigator.pop(context, 'left'),
            ),
            ListTile(
              leading: const Icon(Icons.arrow_forward),
              title: Text(AppLocalizations.of(context).uiMoveRight),
              onTap: () => Navigator.pop(context, 'right'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: Text(AppLocalizations.of(context).uiDeleteSheet),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'rename') {
      final controller = TextEditingController(text: sheet.name);
      final route = DialogRoute<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(AppLocalizations.of(context).uiRenameSheet),
          content: TextField(controller: controller, autofocus: true),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(AppLocalizations.of(context).cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: Text(AppLocalizations.of(context).save),
            ),
          ],
        ),
      );
      final name = await Navigator.of(context).push(route);
      await route.completed;
      controller.dispose();
      if (name != null) {
        _mutate(() => widget.document.renameSheet(sheet.part, name));
      }
      return;
    }
    _mutate(() {
      switch (action) {
        case 'left':
          widget.document.moveSheet(sheet.part, -1);
        case 'right':
          widget.document.moveSheet(sheet.part, 1);
        case 'delete':
          widget.document.deleteSheet(sheet.part);
      }
    });
  }

  TextEditingController _controllerFor(String address) =>
      _controllers.putIfAbsent(
        address,
        () => TextEditingController(
          text: widget.document.readCell(address).value ?? '',
        ),
      );

  void _select(String address, {bool extend = false}) {
    final range = extend ? _makeRange(_activeAddress, address) : address;
    if (_activeAddress == address && _selectionRange == range) return;
    setState(() {
      _activeAddress = address;
      _selectionRange = range;
      _syncFormulaBar();
    });
    widget.onSelectionChanged?.call(range);
  }

  static bool _containsAddress(String range, String address) {
    final parts = range.split(':');
    final start = _coordinate(parts.first);
    final end = _coordinate(parts.length > 1 ? parts[1] : parts.first);
    final target = _coordinate(address);
    final left = start.$1 < end.$1 ? start.$1 : end.$1;
    final right = start.$1 > end.$1 ? start.$1 : end.$1;
    final top = start.$2 < end.$2 ? start.$2 : end.$2;
    final bottom = start.$2 > end.$2 ? start.$2 : end.$2;
    return target.$1 >= left &&
        target.$1 <= right &&
        target.$2 >= top &&
        target.$2 <= bottom;
  }

  static String _makeRange(String first, String second) {
    final a = _coordinate(first);
    final b = _coordinate(second);
    return '${_columnName(a.$1)}${a.$2}:${_columnName(b.$1)}${b.$2}';
  }

  static (int, int) _coordinate(String address) {
    final column = RegExp(r'^[A-Z]+').firstMatch(address)?.group(0) ?? 'A';
    final row =
        int.tryParse(RegExp(r'[0-9]+$').firstMatch(address)?.group(0) ?? '1') ??
        1;
    var number = 0;
    for (final code in column.codeUnits) {
      number = number * 26 + code - 64;
    }
    return (number - 1, row);
  }

  void _syncFormulaBar() {
    _syncingFormula = true;
    final cell = widget.document.readCell(_activeAddress);
    final cellController = _controllerFor(_activeAddress);
    final displayValue = cell.value ?? '';
    if (cellController.text != displayValue) {
      cellController.value = TextEditingValue(
        text: displayValue,
        selection: TextSelection.collapsed(offset: displayValue.length),
      );
    }
    _formulaController.value = TextEditingValue(
      text: cell.formula == null ? cell.value ?? '' : '=${cell.formula}',
      selection: TextSelection.collapsed(
        offset: (cell.formula == null ? cell.value ?? '' : '=${cell.formula}')
            .length,
      ),
    );
    _syncingFormula = false;
  }

  void _syncControllers() {
    for (final entry in _controllers.entries) {
      final value = widget.document.readCell(entry.key).value ?? '';
      if (entry.value.text == value) continue;
      entry.value.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
    }
    _syncFormulaBar();
  }

  void _formulaChanged() {
    if (!_syncingFormula) _setValue(_activeAddress, _formulaController.text);
  }

  void _setValue(String address, String value) {
    _mutate(() {
      if (value.startsWith('=')) {
        widget.document.setFormula(address, value);
      } else {
        widget.document.setText(address, value);
      }
    }, sync: false);
    if (mounted) setState(_syncFormulaBar);
  }

  void _mutate(void Function() mutation, {bool sync = true}) {
    final before = widget.document.snapshot();
    mutation();
    final after = widget.document.snapshot();
    if (!_sameBytes(before, after)) widget.onEdit?.call(before, after);
    if (sync && mounted) {
      _syncControllers();
      setState(() {});
    }
  }

  static String _columnName(int number) {
    var value = number + 1;
    final output = StringBuffer();
    while (value > 0) {
      final remainder = (value - 1) % 26;
      output.writeCharCode(65 + remainder);
      value = (value - 1) ~/ 26;
    }
    return output.toString().split('').reversed.join();
  }

  static bool _sameBytes(Uint8List left, Uint8List right) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      if (left[index] != right[index]) return false;
    }
    return true;
  }

  static Color? _colorFromExcel(String? value) {
    if (value == null || value.isEmpty) return null;
    final normalized = value.replaceFirst('#', '');
    final hex = normalized.length == 6 ? 'FF$normalized' : normalized;
    final parsed = int.tryParse(hex, radix: 16);
    return parsed == null ? null : Color(parsed);
  }
}

SpreadsheetDocument _decodeSpreadsheet(Uint8List bytes) {
  final package = OoxmlPackage.open(bytes);
  XlsxPackageValidator.validate(package);
  return SpreadsheetDocument(package);
}

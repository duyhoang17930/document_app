import '../../../src/l10n/app_localizations.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';

import 'spreadsheet_document.dart';
import '../../../src/screens/spreadsheet_formula_dialog.dart';
import 'spreadsheet_editing_session.dart';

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
    this.session,
    this.onSelectionChanged,
    super.key,
  });

  final SpreadsheetDocument document;
  final ValueChanged<EditCommand>? onEdit;
  final SpreadsheetEditingSession? session;
  final ValueChanged<String>? onSelectionChanged;

  @override
  State<SpreadsheetGrid> createState() => _SpreadsheetGridState();
}

class _SpreadsheetGridState extends State<SpreadsheetGrid> {
  late SpreadsheetEditingSession _session;
  final FocusNode _cellFocus = FocusNode();
  final FocusNode _formulaFocus = FocusNode();
  final FocusNode _gridFocus = FocusNode();
  final ScrollController _horizontalController = ScrollController();
  String _activeAddress = 'A1';
  String _selectionRange = 'A1';
  bool _extendSelection = false;
  final ScrollController _verticalController = ScrollController();
  final ScrollController _frozenController = ScrollController();
  List<double> _rowOffsets = [];
  Object? _offsetKey;
  String _selectionAnchor = 'A1';

  int _columnCount = 50;
  int _rowCount = 10000;
  Object? _extentKey;
  List<double> _columnOffsets = [];

  void _expandTo(String range) {
    for (final address in range.split(':')) {
      final point = _coordinate(address);
      if (point.$1 >= 16384 || point.$2 > 1048576) {
        throw const FormatException('Address exceeds spreadsheet limits');
      }
      if (point.$1 >= _columnCount) {
        _columnCount = (point.$1 + 20).clamp(50, 16384);
      }
      if (point.$2 > _rowCount) {
        _rowCount = (point.$2 + 100).clamp(10000, 1048576);
      }
    }
  }

  List<int> _visibleColumns(BuildContext context) {
    final scroll = _horizontalController.hasClients
        ? _horizontalController.offset
        : 0.0;
    final end = scroll + MediaQuery.sizeOf(context).width + 200;
    var low = 0, high = _columnCount;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (_columnOffsets[mid + 1] < scroll - 200) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    final result = <int>{
      for (
        var c = 0;
        c < widget.document.frozenPanes.columns.clamp(0, _columnCount);
        c++
      )
        c,
      for (var c = low; c < _columnCount && _columnOffsets[c] < end; c++) c,
    };
    for (final range in widget.document.mergedRanges) {
      final a = _coordinate(range.split(':').first).$1;
      final b = _coordinate(range.split(':').last).$1;
      if (a < _columnCount &&
          _columnOffsets[a] < end &&
          _columnOffsets[(b + 1).clamp(0, _columnCount)] >= scroll) {
        result.add(a);
      }
    }
    return result.toList()..sort();
  }

  static const _rowHeaderWidth = 54.0;

  int get _frozenRows {
    var count = widget.document.frozenPanes.rows.clamp(0, _rowCount);
    var changed = true;
    while (changed) {
      changed = false;
      for (final range in widget.document.mergedRanges) {
        final first = _coordinate(range.split(':').first).$2;
        final last = _coordinate(range.split(':').last).$2;
        if (first <= count && last > count) {
          count = last;
          changed = true;
        }
      }
    }
    return count.clamp(0, _rowCount);
  }

  @override
  void initState() {
    super.initState();
    _session =
        widget.session ??
        SpreadsheetEditingSession(widget.document, onEdit: widget.onEdit);
    _session.addListener(_sessionChanged);
    _formulaFocus.addListener(_formulaFocused);
    _horizontalController.addListener(_scrollColumns);
    _verticalController.addListener(_scrollColumns);
    _frozenController.addListener(_scrollColumns);
  }

  @override
  void didUpdateWidget(covariant SpreadsheetGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.session, widget.session) ||
        !identical(oldWidget.document, widget.document)) {
      _session.removeListener(_sessionChanged);
      if (oldWidget.session == null) _session.dispose();
      _session =
          widget.session ??
          SpreadsheetEditingSession(widget.document, onEdit: widget.onEdit);
      _session.addListener(_sessionChanged);
    }
  }

  void _sessionChanged() {
    if (mounted) setState(() {});
  }

  void _formulaFocused() {
    if (_formulaFocus.hasFocus) _session.begin(_activeAddress);
  }

  @override
  void dispose() {
    _session.removeListener(_sessionChanged);
    if (widget.session == null) _session.dispose();
    _cellFocus.dispose();
    _formulaFocus.dispose();
    _gridFocus.dispose();
    _horizontalController.dispose();
    _verticalController.dispose();
    _frozenController.dispose();
    super.dispose();
  }

  void _scrollColumns() {
    if (!mounted) return;
    setState(() {
      if (_verticalController.hasClients &&
          _verticalController.position.extentAfter < 500) {
        _rowCount = (_rowCount + 1000).clamp(10000, 1048576);
      }
      if (_horizontalController.hasClients &&
          _horizontalController.position.extentAfter < 200) {
        _columnCount = (_columnCount + 20).clamp(50, 16384);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final extentKey = (
      widget.document.package,
      widget.document.package.revision,
      widget.document.sheetPart,
    );
    if (_extentKey != extentKey) {
      for (final address in widget.document.populatedAddresses) {
        _expandTo(address);
      }
      for (final range in widget.document.mergedRanges) {
        _expandTo(range);
      }
      _extentKey = extentKey;
    }
    final key = (
      _rowCount,
      _columnCount,
      widget.document.layoutRevision,
      widget.document.sheetPart,
      MediaQuery.textScalerOf(context).scale(1),
    );
    if (_offsetKey != key) {
      _columnOffsets = [_rowHeaderWidth];
      for (var c = 0; c < _columnCount; c++) {
        _columnOffsets.add(
          _columnOffsets.last + widget.document.columnWidth(_columnName(c)),
        );
      }
      _rowOffsets = [0];
      for (var row = 1; row <= _rowCount; row++) {
        _rowOffsets.add(_rowOffsets.last + _height(context, row));
      }
      _offsetKey = key;
    }
    final sheets = widget.document.sheets;
    return Focus(
      focusNode: _gridFocus,
      onFocusChange: (inside) {
        if (!inside && _session.isEditing) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && !_gridFocus.hasFocus) _session.commit();
          });
        }
      },
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape &&
            _session.isEditing) {
          _session.cancel();
          _cellFocus.unfocus();
          _formulaFocus.unfocus();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Column(
        children: [
          TextField(
            controller: _session.controller,
            focusNode: _formulaFocus,
            textInputAction: TextInputAction.done,
            onTap: () => _session.begin(_activeAddress),
            onSubmitted: (_) => _finishEditing(),
            decoration: InputDecoration(
              prefixIcon: IconButton(
                tooltip: 'Extend selection: tap the last cell of a range',
                isSelected: _extendSelection,
                onPressed: () => setState(() {
                  _extendSelection = !_extendSelection;
                  _selectionAnchor = _activeAddress;
                }),
                icon: const Icon(Icons.select_all),
              ),
              suffixIcon: IconButton(
                tooltip: 'Select range',
                icon: const Icon(Icons.grid_on),
                onPressed: _promptRange,
              ),
              labelText: 'Selection: $_selectionRange',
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
                  width: _columnOffsets.last,
                  child: Column(
                    children: [
                      _headerRow(context),
                      if (_frozenRows > 0)
                        SizedBox(
                          height: (_frozenRows * 48.0).clamp(
                            48,
                            MediaQuery.sizeOf(context).height * .3,
                          ),
                          child: ListView.builder(
                            controller: _frozenController,
                            itemCount: _frozenRows,
                            itemBuilder: (context, index) =>
                                _rowGroup(context, index + 1),
                          ),
                        ),
                      Expanded(
                        child: ListView.builder(
                          controller: _verticalController,
                          itemCount: _rowCount - _frozenRows,
                          itemBuilder: (context, index) =>
                              _rowGroup(context, index + 1 + _frozenRows),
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
      ),
    );
  }

  Widget _pinColumns(List<Widget> scrolling, List<Widget> pinned) {
    final scroll = _horizontalController.hasClients
        ? _horizontalController.offset
        : 0.0;
    return Stack(
      children: [
        Row(children: scrolling),
        Positioned(
          left: scroll,
          top: 0,
          child: Row(children: pinned),
        ),
      ],
    );
  }

  Widget _headerRow(BuildContext context) {
    final frozen = widget.document.frozenPanes.columns.clamp(0, _columnCount);
    final cells = <Widget>[SizedBox(width: _rowHeaderWidth)];
    final pinned = <Widget>[_headerCell(context, '', _rowHeaderWidth, 30)];
    var left = _rowHeaderWidth;
    for (final column in _visibleColumns(context)) {
      final start = _columnOffsets[column],
          width = _columnOffsets[column + 1] - _columnOffsets[column];
      if (start > left) cells.add(SizedBox(width: start - left));
      final cell = _headerCell(context, _columnName(column), width, 30);
      cells.add(column < frozen ? SizedBox(width: width) : cell);
      if (column < frozen) pinned.add(cell);
      left = start + width;
    }
    if (left < _columnOffsets.last) {
      cells.add(SizedBox(width: _columnOffsets.last - left));
    }
    return _pinColumns(cells, pinned);
  }

  Widget _row(BuildContext context, int row, {bool suppressMerges = false}) {
    if (!widget.document.rowMatchesFilters(row)) return const SizedBox.shrink();
    final height = widget.document
        .rowHeight(row)
        .clamp(48 * MediaQuery.textScalerOf(context).scale(1), double.infinity);
    final scroll = _horizontalController.hasClients
        ? _horizontalController.offset
        : 0.0;
    final viewport = MediaQuery.sizeOf(context).width;
    final frozen = widget.document.frozenPanes.columns.clamp(0, _columnCount);
    var left = _rowHeaderWidth;
    final cells = <Widget>[SizedBox(width: _rowHeaderWidth)];
    final pinned = <Widget>[
      _headerCell(context, '$row', _rowHeaderWidth, height),
    ];
    for (final column in _visibleColumns(context)) {
      if (_columnOffsets[column] < left) continue;
      if (_columnOffsets[column] > left) {
        cells.add(SizedBox(width: _columnOffsets[column] - left));
      }
      left = _columnOffsets[column];
      final name = _columnName(column);
      var width = widget.document.columnWidth(name);
      String? merged;
      for (final range in widget.document.mergedRanges) {
        if (_containsAddress(range, '$name$row')) {
          merged = range;
          break;
        }
      }
      if (merged != null) {
        final bounds = merged.split(':');
        final start = _coordinate(bounds.first);
        final end = _coordinate(bounds.last);
        if (column != start.$1) continue;
        width = 0;
        for (var c = start.$1; c <= end.$1; c++) {
          width += widget.document.columnWidth(_columnName(c));
        }
      }
      final visible =
          left + width >= scroll - width && left <= scroll + viewport + width;
      final cell = (visible || column < frozen)
          ? _cell(context, '$name$row', height, width: width, merged: merged)
          : SizedBox(width: width, height: height);
      cells.add(
        column < frozen || (suppressMerges && merged != null)
            ? SizedBox(width: width, height: height)
            : cell,
      );
      if (column < frozen && !(suppressMerges && merged != null)) {
        pinned.add(
          _cell(context, '$name$row', height, width: width, merged: merged),
        );
      }
      left += width;
    }
    if (left < _columnOffsets.last) {
      cells.add(SizedBox(width: _columnOffsets.last - left));
    }
    return _pinColumns(cells, pinned);
  }

  double _height(BuildContext context, int row) =>
      widget.document.rowMatchesFilters(row)
      ? widget.document
            .rowHeight(row)
            .clamp(
              48 * MediaQuery.textScalerOf(context).scale(1),
              double.infinity,
            )
      : 0;

  Widget _rowGroup(BuildContext context, int row) {
    final ranges = widget.document.mergedRanges;
    var first = row;
    var last = row;
    var changed = true;
    while (changed) {
      changed = false;
      for (final range in ranges) {
        final ends = range.split(':');
        final a = _coordinate(ends.first).$2;
        final b = _coordinate(ends.last).$2;
        if (a <= last && b >= first && (a < first || b > last)) {
          if (a < first) first = a;
          if (b > last) last = b;
          changed = true;
        }
      }
    }
    if (first != row) return const SizedBox.shrink();
    if (first == last) return _row(context, row);
    last = last.clamp(first, _rowCount);
    final controller = first <= _frozenRows
        ? _frozenController
        : _verticalController;
    final visibleTop =
        (controller.hasClients ? controller.offset : 0.0) +
        (first <= _frozenRows ? 0 : _rowOffsets[_frozenRows]) -
        100;
    final visibleBottom = visibleTop + MediaQuery.sizeOf(context).height + 200;
    final scroll = _horizontalController.hasClients
        ? _horizontalController.offset
        : 0.0;
    return Stack(
      children: [
        SizedBox(height: _rowOffsets[last] - _rowOffsets[first - 1]),
        for (var r = first; r <= last; r++)
          if (_rowOffsets[r] >= visibleTop &&
              _rowOffsets[r - 1] <= visibleBottom)
            Positioned(
              left: 0,
              right: 0,
              top: _rowOffsets[r - 1] - _rowOffsets[first - 1],
              child: _row(context, r, suppressMerges: true),
            ),
        for (final range in ranges)
          if (_coordinate(range.split(':').first).$2 >= first &&
              _coordinate(range.split(':').last).$2 <= last)
            Builder(
              builder: (context) {
                final a = _coordinate(range.split(':').first);
                final b = _coordinate(range.split(':').last);
                var left = _rowHeaderWidth;
                var width = 0.0;
                var top = 0.0;
                var height = 0.0;
                for (var c = 0; c < a.$1; c++) {
                  left += widget.document.columnWidth(_columnName(c));
                }
                for (var c = a.$1; c <= b.$1; c++) {
                  width += widget.document.columnWidth(_columnName(c));
                }
                top = _rowOffsets[a.$2 - 1] - _rowOffsets[first - 1];
                height =
                    _rowOffsets[b.$2.clamp(1, _rowCount)] -
                    _rowOffsets[a.$2 - 1];
                if (a.$1 < widget.document.frozenPanes.columns) left += scroll;
                return Positioned(
                  left: left,
                  top: top,
                  child: _cell(
                    context,
                    range.split(':').first,
                    height,
                    width: width,
                    merged: range,
                  ),
                );
              },
            ),
      ],
    );
  }

  Future<void> _promptRange() async {
    final controller = TextEditingController(text: _selectionRange);
    final route = DialogRoute<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Select range'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: 'A1:D20'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (RegExp(
                r'^[A-Za-z]+[1-9][0-9]*(?::[A-Za-z]+[1-9][0-9]*)?$',
              ).hasMatch(controller.text.trim())) {
                final value = controller.text.trim().toUpperCase();
                if (value.split(':').every((address) {
                  final p = _coordinate(address);
                  return p.$1 < 16384 && p.$2 <= 1048576;
                })) {
                  Navigator.pop(context, value);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Range must be within A1:XFD1048576.'),
                    ),
                  );
                }
              }
            },
            child: const Text('Select'),
          ),
        ],
      ),
    );
    final range = await Navigator.of(context).push(route);
    await route.completed;
    controller.dispose();
    if (!mounted || range == null) return;
    setState(() {
      _expandTo(range);
      _selectionRange = range;
      _activeAddress = range.split(':').first;
      _selectionAnchor = _activeAddress;
      _session.select(_activeAddress);
    });
    widget.onSelectionChanged?.call(range);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final point = _coordinate(_activeAddress);
      if (_verticalController.hasClients) {
        _verticalController.jumpTo(
          (_rowOffsets[point.$2 - 1] - _rowOffsets[_frozenRows]).clamp(
            0,
            _verticalController.position.maxScrollExtent,
          ),
        );
      }
      if (_horizontalController.hasClients) {
        _horizontalController.jumpTo(
          (_columnOffsets[point.$1] - _rowHeaderWidth).clamp(
            0,
            _horizontalController.position.maxScrollExtent,
          ),
        );
      }
    });
  }

  Future<void> _filterColumn(int column) async {
    final range = widget.document.autoFilterRange;
    if (range == null) return;
    final bounds = range.split(':');
    final start = _coordinate(bounds.first);
    final end = _coordinate(bounds.last);
    final values = <String>{
      for (var row = start.$2 + 1; row <= end.$2; row++)
        widget.document.readCell('${_columnName(column)}$row').value ?? '',
    }.toList()..sort();
    final selected = Set<String>.of(
      widget.document.filters[column - start.$1] ?? values.toSet(),
    );
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text('Filter ${_columnName(column)}'),
          content: SizedBox(
            width: 300,
            height: 320,
            child: ListView(
              children: [
                CheckboxListTile(
                  title: const Text('Select all'),
                  value: selected.length == values.length,
                  onChanged: (value) => update(() {
                    selected.clear();
                    if (value == true) selected.addAll(values);
                  }),
                ),
                for (final value in values)
                  CheckboxListTile(
                    title: Text(value.isEmpty ? '(Blank)' : value),
                    value: selected.contains(value),
                    onChanged: (checked) => update(() {
                      checked == true
                          ? selected.add(value)
                          : selected.remove(value);
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, selected),
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    if (mounted && result != null) {
      _mutate(
        () => widget.document.setFilterValues(
          column - start.$1,
          result.length == values.length ? null : result,
        ),
      );
    }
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
    child:
        text.isNotEmpty &&
            RegExp(r'^[A-Z]+$').hasMatch(text) &&
            widget.document.autoFilterRange != null &&
            _coordinate('${text}1').$1 >=
                _coordinate(
                  widget.document.autoFilterRange!.split(':').first,
                ).$1 &&
            _coordinate('${text}1').$1 <=
                _coordinate(widget.document.autoFilterRange!.split(':').last).$1
        ? InkWell(
            onTap: () => _filterColumn(_coordinate('${text}1').$1),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [Text(text), const Icon(Icons.filter_alt, size: 16)],
            ),
          )
        : Text(text),
  );

  Widget _cell(
    BuildContext context,
    String address,
    double rowHeight, {
    double? width,
    String? merged,
  }) {
    final selected = _containsAddress(_selectionRange, address);
    final style = widget.document.styleFor(address);
    final column = RegExp(r'^[A-Z]+').firstMatch(address)?.group(0) ?? 'A';
    return Semantics(
      label: address,
      selected: selected,
      child: Container(
        width: width ?? widget.document.columnWidth(column),
        height: rowHeight,
        decoration: BoxDecoration(
          color: selected
              ? Theme.of(context).colorScheme.primaryContainer
              : _colorFromExcel(style.fillColor) ??
                    Theme.of(context).colorScheme.surface,
          border: Border.all(
            color:
                _colorFromExcel(style.borderColor) ??
                Theme.of(context).colorScheme.outlineVariant,
            width: style.borderStyle == null
                ? 0.5
                : style.borderStyle == 'thick'
                ? 3
                : 1.5,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: merged != null && address != merged.split(':').first
            ? const SizedBox.shrink()
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _select(
                  address,
                  extend:
                      _extendSelection ||
                      HardwareKeyboard.instance.logicalKeysPressed.any(
                        (key) =>
                            key == LogicalKeyboardKey.shiftLeft ||
                            key == LogicalKeyboardKey.shiftRight,
                      ),
                ),
                onDoubleTap: () {
                  _select(address);
                  _session.begin(address);
                  _cellFocus.requestFocus();
                },
                child: _session.isEditing && _session.address == address
                    ? TextField(
                        key: ValueKey('edit-$address'),
                        controller: _session.controller,
                        focusNode: _cellFocus,
                        textInputAction: TextInputAction.done,
                        textAlign: switch (style.horizontalAlignment) {
                          'center' => TextAlign.center,
                          'right' => TextAlign.right,
                          _ => TextAlign.left,
                        },
                        textAlignVertical: switch (style.verticalAlignment) {
                          'top' => TextAlignVertical.top,
                          'bottom' => TextAlignVertical.bottom,
                          _ => TextAlignVertical.center,
                        },
                        maxLines: style.wrapText ? 3 : 1,
                        onSubmitted: (_) => _finishEditing(),
                        style: _cellTextStyle(style),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      )
                    : Align(
                        alignment: Alignment(
                          switch (style.horizontalAlignment) {
                            'center' => 0,
                            'right' => 1,
                            _ => -1,
                          },
                          switch (style.verticalAlignment) {
                            'top' => -1,
                            'bottom' => 1,
                            _ => 0,
                          },
                        ),
                        child: Text(
                          widget.document.displayValue(address),
                          maxLines: style.wrapText ? 3 : 1,
                          overflow: TextOverflow.clip,
                          style: _cellTextStyle(style),
                        ),
                      ),
              ),
      ),
    );
  }

  TextStyle _cellTextStyle(SpreadsheetCellStyle style) => TextStyle(
    color: _colorFromExcel(style.fontColor),
    fontSize: style.fontSize,
    fontWeight: style.bold ? FontWeight.bold : null,
    fontStyle: style.italic ? FontStyle.italic : null,
    decoration: TextDecoration.combine([
      if (style.underline) TextDecoration.underline,
      if (style.strikeThrough) TextDecoration.lineThrough,
    ]),
  );

  void _finishEditing() {
    _cellFocus.unfocus();
    _formulaFocus.unfocus();
    _session.commit();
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
                        _finishEditing();
                        _session.selectSheet(sheet.part);
                        setState(() {
                          _activeAddress = 'A1';
                          _selectionRange = 'A1';
                          _selectionAnchor = 'A1';
                        });
                        widget.onSelectionChanged?.call('A1');
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      TextButton(
        onPressed: () async {
          final address = _activeAddress;
          _finishEditing();
          final formula = await promptSpreadsheetFormula(context, 'SUM');
          if (formula != null && mounted) _setValue(address, formula);
        },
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

  void _select(String address, {bool extend = false}) {
    final range = extend ? _makeRange(_selectionAnchor, address) : address;
    if (!extend) _selectionAnchor = address;
    if (_activeAddress == address && _selectionRange == range) return;
    setState(() {
      _activeAddress = address;
      _selectionRange = range;
      _session.select(_activeAddress);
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

  void _setValue(String address, String value) {
    _finishEditing();
    final edit = widget.document.editCell(address, value);
    if (edit != null) (widget.onEdit ?? _session.onEdit)?.call(edit);
    _session.refresh();
    if (mounted) setState(() {});
  }

  void _mutate(void Function() mutation) {
    _finishEditing();
    try {
      final edit = widget.document.edit(mutation);
      if (edit != null) (widget.onEdit ?? _session.onEdit)?.call(edit);
    } on Object catch (error) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
    _session.refresh();
    if (mounted) setState(() {});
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

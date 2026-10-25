import 'package:document_app/design_system/design_system.dart';
import 'lazy_row_offsets.dart';
import '../../../src/l10n/app_localizations.dart';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';

import 'spreadsheet_document.dart';
import '../../../src/screens/spreadsheet_formula_dialog.dart';
import 'spreadsheet_editing_session.dart';

part 'spreadsheet_grid_controls.dart';

final class XlsxEngine implements DocumentEngine<SpreadsheetDocument> {
  const XlsxEngine();

  @override
  DocumentFileType get fileType => DocumentFileType.xlsx;

  @override
  Future<SpreadsheetDocument> open(Uri source, {String? password}) async {
    if (source.scheme != 'file') {
      throw const UnsupportedFileFailure('non-file XLSX source');
    }
    final watch = Stopwatch()..start();
    final bytes = await File(source.toFilePath()).readAsBytes();
    if (kDebugMode) {
      debugPrint(
        '[XlsxOpen] source-read bytes=${bytes.length} elapsedMs=${watch.elapsedMilliseconds}',
      );
    }
    final document = await compute(_decodeSpreadsheet, bytes);
    if (kDebugMode) {
      debugPrint('[XlsxOpen] ready elapsedMs=${watch.elapsedMilliseconds}');
    }
    return document;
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
    this.readOnly = false,
    super.key,
  });

  final SpreadsheetDocument document;
  final ValueChanged<EditCommand>? onEdit;
  final SpreadsheetEditingSession? session;
  final ValueChanged<String>? onSelectionChanged;
  final bool readOnly;

  @override
  State<SpreadsheetGrid> createState() => _SpreadsheetGridState();
}

class _SpreadsheetGridState extends State<SpreadsheetGrid> {
  void _updateState(VoidCallback update) => setState(update);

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
  double _zoom = 1;
  double _pinchStartZoom = 1;

  double _scrollPixels(ScrollController controller) =>
      controller.positions.firstOrNull?.pixels ?? 0;

  double _columnWidth(String column) =>
      widget.document.columnWidth(column) * _zoom;

  double _maxScrollExtent(ScrollController controller) =>
      controller.positions.firstOrNull?.maxScrollExtent ?? 0;

  double _extentAfter(ScrollController controller) =>
      controller.positions.firstOrNull?.extentAfter ?? 0;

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
    final scroll = _scrollPixels(_horizontalController);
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
    if (_formulaFocus.hasFocus && !widget.readOnly) {
      _session.begin(_activeAddress);
    }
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
          _extentAfter(_verticalController) < 500) {
        _rowCount = (_rowCount + 1000).clamp(10000, 1048576);
      }
      if (_horizontalController.hasClients &&
          _extentAfter(_horizontalController) < 200) {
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
      final usedRange = widget.document.usedRange;
      if (usedRange != null) {
        _expandTo(usedRange);
      } else {
        for (final address in widget.document.populatedAddresses) {
          _expandTo(address);
        }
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
      _zoom,
      MediaQuery.textScalerOf(context).scale(1),
    );
    if (_offsetKey != key) {
      _columnOffsets = [_rowHeaderWidth];
      for (var c = 0; c < _columnCount; c++) {
        _columnOffsets.add(_columnOffsets.last + _columnWidth(_columnName(c)));
      }
      _rowOffsets = LazyRowOffsets(_rowCount, (row) => _height(context, row));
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
          if (!widget.readOnly)
            SizedBox(
              height: 36,
              child: TextField(
                controller: _session.controller,
                focusNode: _formulaFocus,
                readOnly: widget.readOnly,
                textInputAction: TextInputAction.done,
                onTap: widget.readOnly
                    ? null
                    : () => _session.begin(_activeAddress),
                onSubmitted: (_) => _finishEditing(),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: 32,
                  ),
                  suffixIconConstraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: 32,
                  ),
                  prefixIcon: IconButton(
                    tooltip: 'Extend selection: tap the last cell of a range',
                    isSelected: _extendSelection,
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 32,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: () => setState(() {
                      _extendSelection = !_extendSelection;
                      _selectionAnchor = _activeAddress;
                    }),
                    icon: const AppIconifyMaterial(Icons.select_all),
                  ),
                  suffixIcon: IconButton(
                    tooltip: 'Select range',
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 32,
                    ),
                    padding: EdgeInsets.zero,
                    icon: const AppIconifyMaterial(Icons.grid_on),
                    onPressed: _promptRange,
                  ),
                  labelText: 'Selection: $_selectionRange',
                  hintText: AppLocalizations.of(context).uiFormulaOrValue,
                ),
              ),
            ),
          if (!widget.readOnly) const SizedBox(height: 3),
          Expanded(
            child: RawGestureDetector(
              behavior: HitTestBehavior.translucent,
              gestures: <Type, GestureRecognizerFactory>{
                _TwoFingerZoomRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                      _TwoFingerZoomRecognizer
                    >(() => _TwoFingerZoomRecognizer(), (recognizer) {
                      recognizer.onStart = () => _pinchStartZoom = _zoom;
                      recognizer.onUpdate = (scale) {
                        final next = (_pinchStartZoom * scale)
                            .clamp(.5, 2.0)
                            .toDouble();
                        if ((next - _zoom).abs() < .005) return;
                        setState(() => _zoom = next);
                      };
                    }),
              },
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  Scrollbar(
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
                                height: _frozenViewportHeight(context),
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
                  for (final drawing in widget.document.drawingObjects)
                    if (_drawingRect(context, drawing) case final rect?
                        when rect.width > 0 && rect.height > 0)
                      Positioned.fromRect(
                        rect: rect,
                        child: IgnorePointer(
                          child: drawing.image != null
                              ? Image.memory(
                                  drawing.image!,
                                  fit: BoxFit.fill,
                                  filterQuality: FilterQuality.medium,
                                  gaplessPlayback: true,
                                )
                              : drawing.chart != null
                              ? CustomPaint(
                                  painter: _SpreadsheetChartPainter(
                                    drawing.chart!,
                                  ),
                                  size: Size.infinite,
                                )
                              : _SpreadsheetShapePreview(drawing: drawing),
                        ),
                      ),
                ],
              ),
            ),
          ),
          if (!widget.readOnly) _sheetBar(context, sheets),
        ],
      ),
    );
  }

  Rect? _drawingRect(BuildContext context, SpreadsheetDrawingObject drawing) {
    final horizontal = _scrollPixels(_horizontalController);
    final vertical = _scrollPixels(_verticalController);
    final frozenColumns = widget.document.frozenPanes.columns;
    final frozenRows = _frozenRows;
    double columnPosition(int column, double offset) {
      final index = column.clamp(0, _columnOffsets.length - 1);
      final pinned = column < frozenColumns;
      return _columnOffsets[index] + offset * _zoom - (pinned ? 0 : horizontal);
    }

    double rowPosition(int row, double offset) {
      final index = row.clamp(0, _rowOffsets.length - 1);
      final content = _rowOffsets[index] + offset * _zoom;
      if (row < frozenRows) {
        return 16 * _zoom + content - _scrollPixels(_frozenController);
      }
      if (frozenRows == 0) return 16 * _zoom + content - vertical;
      final frozenHeight = _frozenViewportHeight(context);
      return 16 * _zoom +
          frozenHeight +
          content -
          _rowOffsets[frozenRows] -
          vertical;
    }

    final left = drawing.absoluteLeft == null
        ? columnPosition(drawing.fromColumn, drawing.fromColumnOffset)
        : _rowHeaderWidth + drawing.absoluteLeft! * _zoom - horizontal;
    final top = drawing.absoluteTop == null
        ? rowPosition(drawing.fromRow, drawing.fromRowOffset)
        : 16 * _zoom + drawing.absoluteTop! * _zoom - vertical;
    final right = drawing.absoluteWidth == null
        ? columnPosition(drawing.toColumn, drawing.toColumnOffset)
        : left + drawing.absoluteWidth! * _zoom;
    final bottom = drawing.absoluteHeight == null
        ? rowPosition(drawing.toRow, drawing.toRowOffset)
        : top + drawing.absoluteHeight! * _zoom;
    if (![left, top, right, bottom].every((value) => value.isFinite)) {
      return null;
    }
    return Rect.fromLTRB(left, top, right, bottom);
  }

  double _frozenViewportHeight(BuildContext context) {
    var height = 0.0;
    for (var row = 1; row <= _frozenRows; row++) {
      height += _height(context, row);
    }
    return height.clamp(0.0, MediaQuery.sizeOf(context).height * .3);
  }

  Widget _pinColumns(List<Widget> scrolling, List<Widget> pinned) {
    final scroll = _scrollPixels(_horizontalController);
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
    final pinned = <Widget>[
      _headerCell(context, '', _rowHeaderWidth, 16 * _zoom),
    ];
    var left = _rowHeaderWidth;
    for (final column in _visibleColumns(context)) {
      final start = _columnOffsets[column],
          width = _columnOffsets[column + 1] - _columnOffsets[column];
      if (start > left) cells.add(SizedBox(width: start - left));
      final cell = _headerCell(context, _columnName(column), width, 16 * _zoom);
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
    final sourceHeight = widget.document.rowHeight(row) * _zoom;
    if (sourceHeight <= 0 || !widget.document.rowMatchesFilters(row)) {
      return const SizedBox.shrink();
    }
    final height = sourceHeight.clamp(
      16 * MediaQuery.textScalerOf(context).scale(1) * _zoom,
      double.infinity,
    );
    final scroll = _scrollPixels(_horizontalController);
    final viewport = MediaQuery.sizeOf(context).width;
    final frozen = widget.document.frozenPanes.columns.clamp(0, _columnCount);
    var left = _rowHeaderWidth;
    final cells = <Widget>[SizedBox(width: _rowHeaderWidth)];
    final pinned = <Widget>[
      _headerCell(
        context,
        '$row',
        _rowHeaderWidth,
        height,
        textStyle: TextStyle(fontSize: 11 * _zoom),
      ),
    ];
    for (final column in _visibleColumns(context)) {
      if (_columnOffsets[column] < left) continue;
      if (_columnOffsets[column] > left) {
        cells.add(SizedBox(width: _columnOffsets[column] - left));
      }
      left = _columnOffsets[column];
      final name = _columnName(column);
      var width = _columnWidth(name);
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
          width += _columnWidth(_columnName(c));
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

  double _height(BuildContext context, int row) {
    if (!widget.document.rowMatchesFilters(row)) return 0;
    final height = widget.document.rowHeight(row) * _zoom;
    if (height <= 0) return 0;
    return height.clamp(
      16 * MediaQuery.textScalerOf(context).scale(1) * _zoom,
      double.infinity,
    );
  }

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
        _scrollPixels(controller) +
        (first <= _frozenRows ? 0 : _rowOffsets[_frozenRows]) -
        100;
    final visibleBottom = visibleTop + MediaQuery.sizeOf(context).height + 200;
    final scroll = _scrollPixels(_horizontalController);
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
                  left += _columnWidth(_columnName(c));
                }
                for (var c = a.$1; c <= b.$1; c++) {
                  width += _columnWidth(_columnName(c));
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
        for (var r = first; r <= last; r++)
          if (_rowOffsets[r] >= visibleTop &&
              _rowOffsets[r - 1] <= visibleBottom)
            Positioned(
              left: scroll,
              top: _rowOffsets[r - 1] - _rowOffsets[first - 1],
              child: _headerCell(
                context,
                '$r',
                _rowHeaderWidth,
                _height(context, r),
                textStyle: TextStyle(fontSize: 11 * _zoom),
              ),
            ),
      ],
    );
  }

  Widget _headerCell(
    BuildContext context,
    String text,
    double width,
    double height, {
    TextStyle? textStyle,
  }) => Container(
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
              children: [
                Text(text),
                const AppIconifyMaterial(Icons.filter_alt, size: 16),
              ],
            ),
          )
        : Text(text, style: textStyle),
  );

  Widget _cell(
    BuildContext context,
    String address,
    double rowHeight, {
    double? width,
    String? merged,
  }) {
    final selected = _containsAddress(_selectionRange, address);
    final cellData = widget.document.readCell(address);
    final style = merged == null
        ? widget.document.styleFor(address)
        : widget.document.mergedStyleFor(merged);
    final gridLines = widget.document.showGridLines;
    final gridColor = Theme.of(context).colorScheme.outlineVariant;
    BorderSide side(String? borderStyle, String? borderColor) {
      if (borderStyle == null || borderStyle == 'none') {
        return gridLines
            ? BorderSide(color: gridColor, width: .5)
            : BorderSide.none;
      }
      if (const {
        'dotted',
        'dashed',
        'dashDot',
        'dashDotDot',
        'slantDashDot',
        'mediumDashed',
        'mediumDashDot',
        'mediumDashDotDot',
        'double',
      }.contains(borderStyle)) {
        return BorderSide.none;
      }
      final width = switch (borderStyle) {
        'hair' => .5,
        'thin' || 'dotted' || 'dashed' || 'dashDot' || 'dashDotDot' => .8,
        'medium' ||
        'mediumDashed' ||
        'mediumDashDot' ||
        'mediumDashDotDot' => 1.5,
        'thick' || 'double' => 2.5,
        _ => 1.0,
      };
      return BorderSide(
        color: _colorFromExcel(borderColor) ?? gridColor,
        width: width,
      );
    }

    final column = RegExp(r'^[A-Z]+').firstMatch(address)?.group(0) ?? 'A';
    return Semantics(
      label: address,
      selected: selected,
      child: CustomPaint(
        foregroundPainter: _SpreadsheetCellBorderPainter(
          topStyle: style.topBorderStyle,
          topColor: _colorFromExcel(style.topBorderColor) ?? gridColor,
          rightStyle: style.rightBorderStyle,
          rightColor: _colorFromExcel(style.rightBorderColor) ?? gridColor,
          bottomStyle: style.bottomBorderStyle,
          bottomColor: _colorFromExcel(style.bottomBorderColor) ?? gridColor,
          leftStyle: style.leftBorderStyle,
          leftColor: _colorFromExcel(style.leftBorderColor) ?? gridColor,
        ),
        child: Container(
          width: width ?? _columnWidth(column),
          height: rowHeight,
          decoration: BoxDecoration(
            color: selected
                ? Theme.of(context).colorScheme.primaryContainer
                : _colorFromExcel(style.fillColor) ??
                      Theme.of(context).colorScheme.surface,
            border: Border(
              top: side(style.topBorderStyle, style.topBorderColor),
              right: side(style.rightBorderStyle, style.rightBorderColor),
              bottom: side(style.bottomBorderStyle, style.bottomBorderColor),
              left: side(style.leftBorderStyle, style.leftBorderColor),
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
                  onDoubleTap: widget.readOnly
                      ? null
                      : () {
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
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: widget.document.displayValue(
                                    address,
                                    cell: cellData,
                                    style: style,
                                  ),
                                ),
                                if (style.conditionalIcon != null)
                                  TextSpan(
                                    text: ' ${style.conditionalIcon}',
                                    style: TextStyle(
                                      color: _colorFromExcel(
                                        style.conditionalIconColor,
                                      ),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                              ],
                            ),
                            maxLines: style.wrapText ? 3 : 1,
                            overflow: TextOverflow.clip,
                            style: _cellTextStyle(style),
                          ),
                        ),
                ),
        ),
      ),
    );
  }

  TextStyle _cellTextStyle(SpreadsheetCellStyle style) => TextStyle(
    color: _colorFromExcel(style.fontColor),
    fontSize: (style.fontSize ?? 11) * (4 / 3) * _zoom,
    fontFamily: style.fontFamily,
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
    } on Object {
      AppAnnouncementBar.show(
        context,
        message: AppLocalizations.of(context).actionFailed,
        kind: AppAnnouncementKind.error,
      );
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
  final watch = Stopwatch()..start();
  final package = OoxmlPackage.open(bytes);
  final document = SpreadsheetDocument(package);
  if (kDebugMode) {
    debugPrint(
      '[XlsxOpen] package-decoded elapsedMs=${watch.elapsedMilliseconds}',
    );
  }
  return document;
}

class _SpreadsheetShapePreview extends StatelessWidget {
  const _SpreadsheetShapePreview({required this.drawing});

  final SpreadsheetDrawingObject drawing;

  Color? _color(String? value) {
    if (value == null) return null;
    final normalized = value.replaceFirst('#', '');
    final hex = normalized.length == 6 ? 'FF$normalized' : normalized;
    final parsed = int.tryParse(hex, radix: 16);
    return parsed == null ? null : Color(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final border = _color(drawing.shapeBorder);
    return Container(
      decoration: BoxDecoration(
        color: _color(drawing.shapeFill),
        border: border == null ? null : Border.all(color: border),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(4),
      child: Text(
        drawing.shapeText ?? '',
        textAlign: TextAlign.center,
        overflow: TextOverflow.clip,
        style: const TextStyle(fontSize: 11, color: Color(0xFF333333)),
      ),
    );
  }
}

class _TwoFingerZoomRecognizer extends OneSequenceGestureRecognizer {
  final Map<int, Offset> _points = {};
  double _startDistance = 0;
  bool _pinching = false;
  VoidCallback? onStart;
  ValueChanged<double>? onUpdate;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    startTrackingPointer(event.pointer, event.transform);
    _points[event.pointer] = event.localPosition;
    if (_points.length == 2) {
      final points = _points.values.toList(growable: false);
      _startDistance = (points[1] - points[0]).distance;
      _pinching = _startDistance > 0;
      if (_pinching) {
        onStart?.call();
        resolve(GestureDisposition.accepted);
      }
    }
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent && _points.containsKey(event.pointer)) {
      _points[event.pointer] = event.localPosition;
      if (_pinching && _points.length >= 2 && _startDistance > 0) {
        final points = _points.values.take(2).toList(growable: false);
        onUpdate?.call((points[1] - points[0]).distance / _startDistance);
      }
    }
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      _points.remove(event.pointer);
      stopTrackingPointer(event.pointer);
      if (_points.length < 2) {
        _pinching = false;
        _startDistance = 0;
      }
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'two-finger spreadsheet zoom';
}

class _SpreadsheetCellBorderPainter extends CustomPainter {
  const _SpreadsheetCellBorderPainter({
    required this.topStyle,
    required this.topColor,
    required this.rightStyle,
    required this.rightColor,
    required this.bottomStyle,
    required this.bottomColor,
    required this.leftStyle,
    required this.leftColor,
  });

  final String? topStyle, rightStyle, bottomStyle, leftStyle;
  final Color topColor, rightColor, bottomColor, leftColor;

  double _width(String style) => switch (style) {
    'hair' => .5,
    'thin' || 'dotted' || 'dashed' || 'dashDot' || 'dashDotDot' => .8,
    'medium' || 'mediumDashed' || 'mediumDashDot' || 'mediumDashDotDot' => 1.5,
    'thick' || 'double' => 2.5,
    _ => 1,
  };

  void _drawEdge(
    Canvas canvas,
    Offset start,
    Offset end,
    String? style,
    Color color,
  ) {
    if (style == null || style == 'none') return;
    final width = _width(style);
    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..style = PaintingStyle.stroke;
    if (style == 'double') {
      final delta = end - start;
      final normal = Offset(-delta.dy, delta.dx);
      final length = normal.distance;
      if (length == 0) return;
      final offset = normal / length * 1.5;
      canvas.drawLine(start + offset, end + offset, paint..strokeWidth = 1);
      canvas.drawLine(start - offset, end - offset, paint);
      return;
    }
    if (!const {
      'dotted',
      'dashed',
      'dashDot',
      'dashDotDot',
      'slantDashDot',
      'mediumDashed',
      'mediumDashDot',
      'mediumDashDotDot',
    }.contains(style)) {
      canvas.drawLine(start, end, paint);
      return;
    }
    final delta = end - start;
    final length = delta.distance;
    if (length == 0) return;
    final direction = delta / length;
    final dot = style == 'dotted';
    final dash =
        const {
          'dashDot',
          'dashDotDot',
          'slantDashDot',
          'mediumDashDot',
          'mediumDashDotDot',
        }.contains(style)
        ? 6.0
        : 5.0;
    final gap = dot ? 3.0 : 3.0;
    var offset = 0.0;
    while (offset < length) {
      final segment = dot ? .1 : math.min(dash, length - offset);
      if (dot) {
        canvas.drawCircle(
          start + direction * offset,
          width / 2,
          Paint()..color = color,
        );
      } else {
        canvas.drawLine(
          start + direction * offset,
          start + direction * (offset + segment),
          paint,
        );
      }
      offset += segment + gap;
      if (style == 'dashDot' ||
          style == 'slantDashDot' ||
          style == 'mediumDashDot') {
        offset += 2;
      }
      if (style == 'dashDotDot' || style == 'mediumDashDotDot') offset += 4;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    _drawEdge(canvas, Offset.zero, Offset(size.width, 0), topStyle, topColor);
    _drawEdge(
      canvas,
      Offset(size.width, 0),
      Offset(size.width, size.height),
      rightStyle,
      rightColor,
    );
    _drawEdge(
      canvas,
      Offset(0, size.height),
      Offset(size.width, size.height),
      bottomStyle,
      bottomColor,
    );
    _drawEdge(
      canvas,
      Offset.zero,
      Offset(0, size.height),
      leftStyle,
      leftColor,
    );
  }

  @override
  bool shouldRepaint(covariant _SpreadsheetCellBorderPainter oldDelegate) =>
      topStyle != oldDelegate.topStyle ||
      topColor != oldDelegate.topColor ||
      rightStyle != oldDelegate.rightStyle ||
      rightColor != oldDelegate.rightColor ||
      bottomStyle != oldDelegate.bottomStyle ||
      bottomColor != oldDelegate.bottomColor ||
      leftStyle != oldDelegate.leftStyle ||
      leftColor != oldDelegate.leftColor;
}

class _SpreadsheetChartPainter extends CustomPainter {
  const _SpreadsheetChartPainter(this.chart);

  final SpreadsheetChart chart;

  static const _palette = [
    Color(0xFF4472C4),
    Color(0xFFED7D31),
    Color(0xFFA5A5A5),
    Color(0xFFFFC000),
    Color(0xFF5B9BD5),
    Color(0xFF70AD47),
  ];

  Color _color(String? value, int index) {
    if (value == null) return _palette[index % _palette.length];
    final normalized = value.replaceFirst('#', '');
    final hex = normalized.length == 6 ? 'FF$normalized' : normalized;
    final parsed = int.tryParse(hex, radix: 16);
    return parsed == null ? _palette[index % _palette.length] : Color(parsed);
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset offset,
    double maxWidth, {
    double size = 9,
    Color color = const Color(0xFF555555),
    FontWeight weight = FontWeight.normal,
    String? fontFamily,
  }) {
    if (text.isEmpty || maxWidth <= 0) return;
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: size,
          color: color,
          fontWeight: weight,
          fontFamily: fontFamily,
        ),
      ),
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);
    painter.paint(canvas, offset);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 2 || size.height <= 2 || chart.series.isEmpty) return;
    final bounds = Offset.zero & size;
    canvas.drawRect(bounds, Paint()..color = Colors.white);
    canvas.drawRect(
      bounds,
      Paint()
        ..color = const Color(0xFFD9DEE7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    final titleHeight = chart.title.isEmpty ? 5.0 : 24.0;
    if (chart.title.isNotEmpty) {
      _drawText(
        canvas,
        chart.title,
        const Offset(10, 5),
        size.width - 20,
        size: 12,
        color: const Color(0xFF30343B),
        weight: FontWeight.w600,
        fontFamily: chart.fontFamily,
      );
    }
    final topLegend = chart.showLegend && chart.legendPosition == 't';
    final rightLegend = chart.showLegend && chart.legendPosition == 'r';
    final bottomLegend = chart.showLegend && !topLegend && !rightLegend;
    final plot = Rect.fromLTRB(
      42,
      titleHeight + (topLegend ? 16 : 0),
      size.width - (rightLegend ? 78 : 8),
      size.height - 25 - (bottomLegend ? 17 : 0),
    );
    if (plot.width <= 8 || plot.height <= 8) return;
    final axis = Paint()
      ..color = const Color(0xFFB8BEC8)
      ..strokeWidth = .7;
    final values = chart.series.expand((series) => series.values);
    final minValue = math.min(0, values.reduce(math.min));
    final maxValue = values.reduce(math.max);
    final safeMax = maxValue == minValue ? minValue + 1 : maxValue;
    final valueRange = safeMax - minValue;
    String formatTick(double value) {
      final code = chart.valueFormatCode?.toLowerCase() ?? '';
      if (code.contains('%')) return '${(value * 100).round()}%';
      if (code.contains(r'$') || code.contains('€') || code.contains('£')) {
        final symbol = code.contains('€')
            ? '€'
            : code.contains('£')
            ? '£'
            : r'$';
        return '$symbol${value.round()}';
      }
      return value.round().toString();
    }

    if (chart.showMajorGridlines) {
      for (var step = 0; step <= 4; step++) {
        final y = plot.bottom - plot.height * step / 4;
        canvas.drawLine(
          Offset(plot.left, y),
          Offset(plot.right, y),
          Paint()
            ..color = step == 0
                ? const Color(0xFFB8BEC8)
                : const Color(0xFFE6E9EF)
            ..strokeWidth = .7,
        );
        _drawText(
          canvas,
          formatTick(minValue + valueRange * step / 4),
          Offset(1, y - 5),
          plot.left - 5,
          size: 7,
          fontFamily: chart.fontFamily,
        );
      }
    }
    canvas.drawLine(
      Offset(plot.left, plot.top),
      Offset(plot.left, plot.bottom),
      axis,
    );
    canvas.drawLine(
      Offset(plot.left, plot.bottom),
      Offset(plot.right, plot.bottom),
      axis,
    );

    String kindOf(SpreadsheetChartSeries series) => series.kind ?? chart.kind;
    final pieSeries = chart.series.where(
      (series) => kindOf(series) == 'pie' || kindOf(series) == 'doughnut',
    );
    if (pieSeries.isNotEmpty && chart.series.length == 1) {
      final pie = pieSeries.first;
      final values = chart.series.first.values
          .map((value) => value.abs())
          .toList();
      final sum = values.fold<double>(0, (total, value) => total + value);
      if (sum <= 0) return;
      final diameter = math.min(plot.width, plot.height) * .9;
      final rect = Rect.fromCenter(
        center: plot.center,
        width: diameter,
        height: diameter,
      );
      var start = -math.pi / 2;
      for (final (index, value) in values.indexed) {
        final sweep = value / sum * math.pi * 2;
        canvas.drawArc(
          rect,
          start,
          sweep,
          true,
          Paint()..color = _color(pie.color, index),
        );
        start += sweep;
      }
      if (chart.kind == 'doughnut') {
        canvas.drawCircle(
          rect.center,
          diameter * .22,
          Paint()..color = Colors.white,
        );
      }
    } else {
      final categoryCount = chart.series
          .map((series) => series.values.length)
          .reduce(math.max);
      final slotWidth = plot.width / categoryCount;
      final barSeries = chart.series
          .where((series) => kindOf(series) == 'bar')
          .toList();
      final columnSeries = chart.series
          .where((series) => kindOf(series) == 'column')
          .toList();
      final lineSeries = chart.series
          .where(
            (series) =>
                const {'line', 'scatter', 'area'}.contains(kindOf(series)),
          )
          .toList();
      if (barSeries.isNotEmpty) {
        final rowHeight = plot.height / categoryCount;
        for (var category = 0; category < categoryCount; category++) {
          final groupHeight = rowHeight * .72;
          final barHeight = groupHeight / barSeries.length;
          for (var index = 0; index < barSeries.length; index++) {
            final values = barSeries[index].values;
            if (category >= values.length) continue;
            final zeroX = plot.left + plot.width * (0 - minValue) / valueRange;
            final valueX =
                plot.left +
                plot.width * (values[category] - minValue) / valueRange;
            canvas.drawRect(
              Rect.fromLTWH(
                math.min(zeroX, valueX),
                plot.top + category * rowHeight + index * barHeight,
                (valueX - zeroX).abs(),
                math.max(1, barHeight - 1),
              ),
              Paint()..color = _color(barSeries[index].color, index),
            );
          }
        }
      }
      if (columnSeries.isNotEmpty) {
        final slotWidth = plot.width / categoryCount;
        final groupWidth = slotWidth * .76;
        final columnWidth = groupWidth / columnSeries.length;
        for (var category = 0; category < categoryCount; category++) {
          for (final (index, series) in columnSeries.indexed) {
            if (category >= series.values.length) continue;
            final zeroY =
                plot.bottom - plot.height * (0 - minValue) / valueRange;
            final valueY =
                plot.bottom -
                plot.height * (series.values[category] - minValue) / valueRange;
            canvas.drawRect(
              Rect.fromLTRB(
                plot.left +
                    category * slotWidth +
                    (slotWidth - groupWidth) / 2 +
                    index * columnWidth,
                math.min(zeroY, valueY),
                plot.left +
                    category * slotWidth +
                    (slotWidth - groupWidth) / 2 +
                    (index + 1) * columnWidth -
                    1,
                math.max(zeroY, valueY),
              ),
              Paint()..color = _color(series.color, index),
            );
          }
        }
      }
      for (final (seriesIndex, series) in lineSeries.indexed) {
        if (series.values.isEmpty) continue;
        final path = Path();
        final points = <Offset>[];
        for (final (index, value) in series.values.indexed) {
          final x =
              plot.left +
              (series.values.length <= 1
                  ? plot.width / 2
                  : plot.width * index / (series.values.length - 1));
          final y = plot.bottom - plot.height * (value - minValue) / valueRange;
          final point = Offset(x, y);
          points.add(point);
          if (index == 0) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        final color = _color(series.color, seriesIndex);
        if (kindOf(series) == 'area' && points.isNotEmpty) {
          final area = Path.from(path)
            ..lineTo(points.last.dx, plot.bottom)
            ..lineTo(points.first.dx, plot.bottom)
            ..close();
          canvas.drawPath(area, Paint()..color = color.withValues(alpha: .18));
        }
        canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..strokeWidth = 2
            ..style = PaintingStyle.stroke,
        );
        for (final point in points) {
          canvas.drawCircle(point, 2.2, Paint()..color = color);
        }
      }
      for (var category = 0; category < categoryCount; category++) {
        if (category < chart.categories.length) {
          _drawText(
            canvas,
            chart.categories[category],
            Offset(plot.left + category * slotWidth, plot.bottom + 3),
            slotWidth,
            size: 7,
            fontFamily: chart.fontFamily,
          );
        }
      }
      if (chart.categoryAxisTitle.isNotEmpty) {
        _drawText(
          canvas,
          chart.categoryAxisTitle,
          Offset(plot.left, size.height - (bottomLegend ? 28 : 10)),
          plot.width,
          size: 8,
          fontFamily: chart.fontFamily,
        );
      }
      if (chart.valueAxisTitle.isNotEmpty) {
        canvas.save();
        canvas.translate(9, plot.center.dy);
        canvas.rotate(-math.pi / 2);
        _drawText(
          canvas,
          chart.valueAxisTitle,
          Offset(-plot.height / 2, -4),
          plot.height,
          size: 8,
          fontFamily: chart.fontFamily,
        );
        canvas.restore();
      }
    }
    if (chart.showLegend) {
      final legendY = topLegend ? titleHeight : size.height - 13;
      var x = rightLegend ? size.width - 72 : 8.0;
      for (final (index, series) in chart.series.indexed) {
        final labelWidth = rightLegend
            ? 70.0
            : size.width / chart.series.length;
        final itemY = rightLegend ? legendY + index * 13 : legendY;
        canvas.drawRect(
          Rect.fromLTWH(x, itemY + 2, 8, 8),
          Paint()..color = _color(series.color, index),
        );
        _drawText(
          canvas,
          series.name,
          Offset(x + 11, itemY),
          labelWidth - 12,
          size: 7,
          fontFamily: chart.fontFamily,
        );
        if (rightLegend) {
          x = size.width - 72;
        } else {
          x += labelWidth;
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SpreadsheetChartPainter oldDelegate) =>
      !identical(oldDelegate.chart, chart);
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:xml/xml.dart';

import 'formula_engine.dart';
import 'package:document_app/core/document_app_core.dart';

part 'spreadsheet_sheets.dart';
part 'spreadsheet_styles.dart';
part 'spreadsheet_ranges.dart';
part 'spreadsheet_calculation.dart';
part 'spreadsheet_structure.dart';
part 'spreadsheet_drawings.dart';

part 'spreadsheet_types.dart';
part 'spreadsheet_xml.dart';

final class SpreadsheetDocument {
  SpreadsheetDocument(OoxmlPackage package, {String? sheetPart})
    : _package = package,
      _sheetPart = sheetPart ?? _firstSheetPart(package);

  OoxmlPackage _package;
  String _sheetPart;
  final _formulaEngine = const SpreadsheetFormulaEngine();
  OoxmlPackage? _cachedPackage;
  int _cachedRevision = -1;
  String? _populatedCellsCacheKey;
  bool _cachedHasPopulatedCells = false;
  final Map<String, XmlDocument> _readCache = {};
  final Map<String, List<XmlElement>> _columnDefinitionsCache = {};
  final Map<String, List<SpreadsheetDrawingObject>> _drawingCache = {};
  OoxmlPackage? _drawingCachePackage;
  int _drawingCacheRevision = -1;
  Map<int, String>? _themeColorCache;
  final Map<String, Map<String, XmlElement>> _cellIndex = {};
  final Map<String, Map<int, XmlElement>> _rowIndex = {};
  final Set<String> _expandedSharedFormulaParts = {};

  // Private read-only views; mutations always go through OoxmlPackage.
  XmlDocument _readXml(String part) {
    if (!identical(_cachedPackage, _package) ||
        _cachedRevision != _package.revision) {
      _readCache.clear();
      _columnDefinitionsCache.clear();
      _drawingCache.clear();
      _themeColorCache = null;
      _cellIndex.clear();
      _rowIndex.clear();
      _cachedPackage = _package;
      _cachedRevision = _package.revision;
    }
    return _readCache.putIfAbsent(part, () => _package.readXml(part));
  }

  XmlElement? _cachedCell(String part, String address) {
    final document = _readXml(part);
    return _cellIndex.putIfAbsent(
      part,
      () => {
        for (final element in document.descendants.whereType<XmlElement>())
          if (element.name.local == 'c' && _attribute(element, 'r') != null)
            _attribute(element, 'r')!: element,
      },
    )[address];
  }

  List<XmlElement> _columnDefinitions() {
    final document = _readXml(_sheetPart);
    return _columnDefinitionsCache.putIfAbsent(
      _sheetPart,
      () =>
          _child(document.rootElement, 'cols')?.childElements
              .where((element) => element.name.local == 'col')
              .toList(growable: false) ??
          const <XmlElement>[],
    );
  }

  int _layoutRevision = 0;
  OoxmlPackage? _layoutPackage;
  int _layoutPackageRevision = -1;
  String? _layoutSignature;
  int get layoutRevision {
    if (!identical(_layoutPackage, _package) ||
        _layoutPackageRevision != _package.revision) {
      final root = _readXml(_sheetPart).rootElement;
      final signature = StringBuffer(_sheetPart);
      for (final tag in ['cols', 'mergeCells', 'sheetViews', 'autoFilter']) {
        signature.write(_child(root, tag)?.toXmlString() ?? '');
      }
      for (final row
          in _child(root, 'sheetData')?.childElements ?? <XmlElement>[]) {
        if (_attribute(row, 'ht') != null ||
            _attribute(row, 'hidden') != null) {
          signature.write(
            '${_attribute(row, 'r')}:${_attribute(row, 'ht')}:${_attribute(row, 'hidden')};',
          );
        }
      }
      // A filter can change row visibility without changing geometry metadata.
      if (_child(root, 'autoFilter') != null) {
        signature.write(_package.revision);
      }
      final next = signature.toString();
      if (next != _layoutSignature) {
        _layoutRevision++;
        _layoutSignature = next;
      }
      _layoutPackage = _package;
      _layoutPackageRevision = _package.revision;
    }
    return _layoutRevision;
  }

  void _finishValueEdit() {
    layoutRevision;
  }

  SpreadsheetCellEdit? editCell(String address, String value) {
    final normalized = _normalizeAddress(address);
    final cell = readCell(normalized);
    if ((cell.formula == null ? cell.value ?? '' : '=${cell.formula}') ==
        value) {
      return null;
    }
    final before = _cachedCell(_sheetPart, normalized)?.copy();
    final rowExisted =
        _findRow(_readXml(_sheetPart), int.parse(_rowPart(normalized))) != null;
    if (value.startsWith('=')) {
      setFormula(normalized, value);
    } else {
      setText(normalized, value);
    }
    return SpreadsheetCellEdit(
      this,
      _sheetPart,
      normalized,
      before,
      _cachedCell(_sheetPart, normalized)?.copy(),
      rowExisted,
    );
  }

  void _restoreCell(
    String part,
    String address,
    XmlElement? state,
    bool rowExisted,
  ) {
    layoutRevision;
    _ensureDependencies();
    _package.patchXml(part, (document) {
      final existing = _findCell(document, address);
      if (state == null) {
        existing?.parent?.children.remove(existing);
      } else {
        final target = existing ?? _ensureCell(document, address);
        final parent = target.parent!;
        final index = parent.children.indexOf(target);
        parent.children[index] = state.copy();
      }
      if (!rowExisted) {
        final row = _findRow(document, int.parse(_rowPart(address)));
        if (row != null && row.childElements.isEmpty) {
          row.parent?.children.remove(row);
        }
      }
    });
    _updateDependency('$part!$address', _child(state, 'f')?.innerText, part);
    _recalculateAffected('$part!$address');
    _finishValueEdit();
  }

  SpreadsheetPartEdit? edit(void Function() mutation) {
    final beforeSheet = _sheetPart;
    late OoxmlChanges changes;
    try {
      changes = _package.captureChanges(mutation);
    } catch (_) {
      _sheetPart = beforeSheet;
      _invalidateDependencies();
      rethrow;
    }
    return changes.isEmpty
        ? null
        : SpreadsheetPartEdit(this, changes, beforeSheet, _sheetPart);
  }

  OoxmlPackage get package => _package;
  String get sheetPart => _sheetPart;
  List<SpreadsheetSheet> get sheets => _readSheets();
  List<String> get sheetParts => [for (final sheet in sheets) sheet.part];

  Uint8List snapshot() => Uint8List.fromList(_package.encode());

  void restore(Uint8List bytes) {
    _package = OoxmlPackage.open(bytes);
    _expandedSharedFormulaParts.clear();
    if (!sheetParts.contains(_sheetPart)) {
      _sheetPart = _firstSheetPart(_package);
    }
  }

  void selectSheet(String partName) {
    if (sheetParts.contains(partName)) _sheetPart = partName;
  }

  SpreadsheetCell readCell(String address) {
    final reference = _resolveReference(address, _sheetPart);
    return _readCellInPart(reference.$1, reference.$2);
  }

  SpreadsheetCell _readCellInPart(String part, String address) {
    _expandSharedFormulas(part);
    final normalized = _normalizeAddress(address);
    final cell = _cachedCell(part, normalized);
    if (cell == null) return SpreadsheetCell(address: normalized);
    final type = _attribute(cell, 't');
    final raw = _child(cell, 'v')?.innerText;
    final value = type == 's'
        ? _sharedString(raw)
        : (type == 'inlineStr' ? _descendant(cell, 't')?.innerText : raw);
    return SpreadsheetCell(
      address: normalized,
      value: value,
      isText: type == 's' || type == 'inlineStr' || type == 'str',
      formula: _child(cell, 'f')?.innerText,
      styleIndex: int.tryParse(_attribute(cell, 's') ?? '') ?? 0,
    );
  }

  List<Object> readRangeValues(String start, String end) {
    final reference = _resolveReference(start, _sheetPart);
    final endReference = _resolveReference(end, reference.$1);
    return [
      for (final address in _rangeAddresses(reference.$2, endReference.$2))
        _readCellInPart(reference.$1, address).value ?? '',
    ];
  }

  List<List<Object>> readRangeMatrix(String range) {
    final parts = range.split(':');
    final values = readRangeValues(
      parts.first,
      parts.length > 1 ? parts[1] : parts.first,
    );
    final start = _addressPart(parts.first);
    final end = _addressPart(parts.length > 1 ? parts[1] : parts.first);
    final columns =
        (_columnNumber(_columnPart(end)) -
                _columnNumber(_columnPart(start)) +
                1)
            .clamp(1, values.length);
    return [
      for (var offset = 0; offset < values.length; offset += columns)
        values.sublist(offset, (offset + columns).clamp(0, values.length)),
    ];
  }

  List<String> get mergedRanges =>
      _child(_readXml(_sheetPart).rootElement, 'mergeCells')?.childElements
          .where((e) => e.name.local == 'mergeCell')
          .map((e) => e.getAttribute('ref')!)
          .toList() ??
      const [];

  SpreadsheetCellStyle mergedStyleFor(String range) =>
      _SpreadsheetStyles(this).mergedStyleFor(range);

  bool get showGridLines =>
      _attribute(
        _child(
          _child(_readXml(_sheetPart).rootElement, 'sheetViews'),
          'sheetView',
        ),
        'showGridLines',
      ) !=
      '0';

  ({int rows, int columns}) get frozenPanes {
    final pane = _child(
      _child(
        _child(_readXml(_sheetPart).rootElement, 'sheetViews'),
        'sheetView',
      ),
      'pane',
    );
    if (_attribute(pane, 'state') != 'frozen') return (rows: 0, columns: 0);
    return (
      rows: int.tryParse(_attribute(pane, 'ySplit') ?? '') ?? 0,
      columns: int.tryParse(_attribute(pane, 'xSplit') ?? '') ?? 0,
    );
  }

  String? get autoFilterRange =>
      _attribute(_child(_readXml(_sheetPart).rootElement, 'autoFilter'), 'ref');

  List<String> get populatedAddresses => _readXml(_sheetPart).descendants
      .whereType<XmlElement>()
      .where((e) => e.name.local == 'c')
      .map((e) => e.getAttribute('r'))
      .whereType<String>()
      .toList();

  String? get usedRange =>
      _attribute(_child(_readXml(_sheetPart).rootElement, 'dimension'), 'ref');

  String displayValue(
    String address, {
    SpreadsheetCell? cell,
    SpreadsheetCellStyle? style,
  }) {
    final value = (cell ?? readCell(address)).value ?? '';
    final number = double.tryParse(value);
    if (number == null) return value;
    final cellStyle = style ?? styleFor(address);
    final format = cellStyle.numberFormatCode;
    final formatSection = (format ?? '').split(';').first;
    final decimals =
        RegExp(r'\.([0#?]+)')
            .firstMatch(formatSection.replaceAll(RegExp(r'"[^"]*"'), ''))
            ?.group(1)
            ?.length ??
        (format == null && cellStyle.numberFormat != 'general' ? 2 : 0);
    if (cellStyle.numberFormat == 'date') {
      final lower = (format ?? '').toLowerCase();
      if (lower.contains('h')) {
        final minutes = ((number - number.floor()) * 24 * 60).round() % 1440;
        var hour = minutes ~/ 60;
        final minute = (minutes % 60).toString().padLeft(2, '0');
        final suffix = lower.contains('am/pm') ? (hour < 12 ? 'AM' : 'PM') : '';
        if (lower.contains('am/pm')) hour = hour % 12 == 0 ? 12 : hour % 12;
        final hourText = hour.toString().padLeft(
          lower.contains('hh') ? 2 : 1,
          '0',
        );
        return '$hourText:$minute${suffix.isEmpty ? '' : ' $suffix'}';
      }
      final date = DateTime(1899, 12, 30).add(Duration(days: number.floor()));
      if (format == null) return date.toIso8601String().split('T').first;
      final month = lower.contains('mmmm')
          ? const [
              'January',
              'February',
              'March',
              'April',
              'May',
              'June',
              'July',
              'August',
              'September',
              'October',
              'November',
              'December',
            ][date.month - 1]
          : lower.contains('mmm')
          ? const [
              'Jan',
              'Feb',
              'Mar',
              'Apr',
              'May',
              'Jun',
              'Jul',
              'Aug',
              'Sep',
              'Oct',
              'Nov',
              'Dec',
            ][date.month - 1]
          : date.month.toString().padLeft(lower.contains('mm') ? 2 : 1, '0');
      final day = date.day.toString().padLeft(
        lower.contains('dd') ? 2 : 1,
        '0',
      );
      final year = lower.contains('yyyy')
          ? date.year.toString()
          : (date.year % 100).toString().padLeft(2, '0');
      if (lower.contains('d') && lower.contains('y')) {
        final separator =
            RegExp(r'[/.-]').allMatches(format).firstOrNull?.group(0) ?? '-';
        return lower.indexOf('y') < lower.indexOf('d')
            ? '$year$separator$month$separator$day'
            : '$month$separator$day$separator$year';
      }
      if (lower.contains('d')) return '$month/$day';
      if (lower.contains('y')) return '$month $year';
      return month;
    }

    final absolute = number.abs();
    final fixed = absolute.toStringAsFixed(decimals);
    final pieces = fixed.split('.');
    var integer = pieces.first;
    if (formatSection.contains(',')) {
      integer = integer.replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (_) => ',',
      );
    }
    final formattedNumber = pieces.length == 1
        ? integer
        : '$integer.${pieces.last}';
    final displayed = number < 0 && formatSection.contains('(')
        ? '($formattedNumber)'
        : number < 0
        ? '-$formattedNumber'
        : formattedNumber;
    switch (cellStyle.numberFormat) {
      case 'number':
        return displayed;
      case 'currency':
        final symbol =
            RegExp(r'[$€£¥]').firstMatch(format ?? '')?.group(0) ?? '\$';
        return '$symbol$displayed';
      case 'percent':
        return '${(number * 100).toStringAsFixed(decimals)}%';
      default:
        return value;
    }
  }

  Map<int, Set<String>> get filters {
    final filter = _child(_readXml(_sheetPart).rootElement, 'autoFilter');
    return {
      if (filter != null)
        for (final column in filter.childElements.where(
          (e) => e.name.local == 'filterColumn' && _child(e, 'filters') != null,
        ))
          int.parse(column.getAttribute('colId')!): column.descendants
              .whereType<XmlElement>()
              .where((e) => e.name.local == 'filter')
              .map((e) => e.getAttribute('val') ?? '')
              .toSet(),
    };
  }

  void setFilterValues(int column, Set<String>? values) {
    _package.patchXml(_sheetPart, (document) {
      final filter = _child(document.rootElement, 'autoFilter');
      if (filter == null) return;
      filter.children.removeWhere(
        (e) =>
            e is XmlElement &&
            e.name.local == 'filterColumn' &&
            e.getAttribute('colId') == '$column',
      );
      if (values != null) {
        filter.children.add(
          XmlElement(
            XmlName('filterColumn'),
            [XmlAttribute(XmlName('colId'), '$column')],
            [
              XmlElement(XmlName('filters'), [], [
                for (final value in values)
                  XmlElement(XmlName('filter'), [
                    XmlAttribute(XmlName('val'), value),
                  ]),
              ]),
            ],
          ),
        );
      }
    });
  }

  bool rowMatchesFilters(int row) {
    final range = autoFilterRange;
    if (range == null) return true;
    final bounds = _rangeBounds(range);
    if (row <= bounds.first.row || row > bounds.last.row) return true;
    for (final entry in filters.entries) {
      if (!entry.value.contains(
        readCell('${_columnName(bounds.first.column + entry.key)}$row').value ??
            '',
      )) {
        return false;
      }
    }
    return true;
  }

  double columnWidth(String column) {
    final index = _columnNumber(column) + 1;
    final hidden = _columnDefinitions().any(
      (element) =>
          (int.tryParse(_attribute(element, 'min') ?? '') ?? 0) <= index &&
          (int.tryParse(_attribute(element, 'max') ?? '') ?? 0) >= index &&
          _attribute(element, 'hidden') == '1',
    );
    if (hidden) return 0;
    return (columnWidthUnits(column) * 7 + 5).clamp(0, 1200).toDouble();
  }

  /// Stored Excel character units, before viewport clamping.
  double columnWidthUnits(String column) {
    // Blank workbooks created from templates can carry a single custom-width
    // column. Use one consistent mobile default until the sheet has content.
    if (!hasPopulatedCells) return 8.43;

    final index = _columnNumber(column) + 1;
    final col = _columnDefinitions()
        .where(
          (element) =>
              (int.tryParse(_attribute(element, 'min') ?? '') ?? 0) <= index &&
              (int.tryParse(_attribute(element, 'max') ?? '') ?? 0) >= index,
        )
        .firstOrNull;
    final excelWidth = double.tryParse(_attribute(col, 'width') ?? '');
    // Excel's default width is about 8.43 characters. Keeping the fallback
    // near that size lets a phone show several columns without zooming out.
    return excelWidth ?? 8.43;
  }

  bool get hasPopulatedCells {
    final cacheKey = '$_sheetPart:${_package.revision}';
    if (_populatedCellsCacheKey != cacheKey) {
      _cachedHasPopulatedCells = _readXml(_sheetPart).descendants
          .whereType<XmlElement>()
          .any((element) => element.name.local == 'c');
      _populatedCellsCacheKey = cacheKey;
    }
    return _cachedHasPopulatedCells;
  }

  double rowHeight(int row) {
    final document = _readXml(_sheetPart);
    final rowElement = _rowIndex.putIfAbsent(
      _sheetPart,
      () => {
        for (final element
            in document.descendants.whereType<XmlElement>().where(
              (e) => e.name.local == 'row',
            ))
          if (int.tryParse(element.getAttribute('r') ?? '') != null)
            int.parse(element.getAttribute('r')!): element,
      },
    )[row];
    if (_attribute(rowElement, 'hidden') == '1') return 0;
    return (double.tryParse(_attribute(rowElement, 'ht') ?? '') ?? 15) *
        (4 / 3);
  }

  void setText(String address, String value) {
    layoutRevision;
    _ensureDependencies();
    final normalized = _normalizeAddress(address);
    _package.patchXml(_sheetPart, (document) {
      final cell = _ensureCell(document, normalized);
      _removeChildren(cell, const {'f', 'v', 'is'});
      final number = num.tryParse(value);
      final numeric =
          number != null && number.isFinite && value.trim() == value;
      _setAttribute(cell, 't', numeric ? null : 'inlineStr');
      cell.children.add(
        numeric
            ? XmlElement(XmlName('v'), [], [XmlText(value)])
            : XmlElement(XmlName('is'), [], [
                XmlElement(
                  XmlName('t'),
                  [XmlAttribute(XmlName('space', 'xml'), 'preserve')],
                  [XmlText(value)],
                ),
              ]),
      );
    });
    _updateDependency('$_sheetPart!$normalized', null, _sheetPart);
    _recalculateAffected('$_sheetPart!$normalized');
    _finishValueEdit();
  }

  void setFormula(String address, String formula) {
    layoutRevision;
    _ensureDependencies();
    final normalized = _normalizeAddress(address);
    final clean = formula.startsWith('=') ? formula.substring(1) : formula;
    _package.patchXml(_sheetPart, (document) {
      final cell = _ensureCell(document, normalized);
      _removeChildren(cell, const {'f', 'is', 'v'});
      _setAttribute(cell, 't', null);
      cell.children.add(
        XmlElement(XmlName('f'), const <XmlAttribute>[], [XmlText(clean)]),
      );
      cell.children.add(
        XmlElement(XmlName('v'), const <XmlAttribute>[], [XmlText('0')]),
      );
    });
    _updateDependency('$_sheetPart!$normalized', clean, _sheetPart);
    _recalculateAffected('$_sheetPart!$normalized');
    _finishValueEdit();
  }

  Map<String, Set<String>> _dependencies = {};
  final Map<String, Set<String>> _dependents = {};
  OoxmlPackage? _dependencyPackage;
  int _dependencyRevision = -1;
  bool _dependenciesComplete = true;
  Set<String> lastRecalculatedCells = {};

  void _writeCellValue(String address, String value) {
    if (value.startsWith('=')) {
      _writeCell(
        address,
        SpreadsheetCell(address: address, formula: value.substring(1)),
      );
    } else {
      _writeCell(address, SpreadsheetCell(address: address, value: value));
    }
  }

  void _writeCell(
    String address,
    SpreadsheetCell source, {
    int rowDelta = 0,
    int columnDelta = 0,
  }) {
    final normalized = _normalizeAddress(address);
    final formula = source.formula == null
        ? null
        : _formulaEngine.translateReferences(
            source.formula!,
            rowDelta: rowDelta,
            columnDelta: columnDelta,
          );
    _package.patchXml(_sheetPart, (document) {
      final cell = _ensureCell(document, normalized);
      _removeChildren(cell, const {'f', 'v', 'is'});
      if (formula != null) {
        _setAttribute(cell, 't', null);
        cell.children.add(
          XmlElement(XmlName('f'), const [], [XmlText(formula)]),
        );
        cell.children.add(XmlElement(XmlName('v'), const [], [XmlText('0')]));
      } else if (!source.isText &&
          num.tryParse(source.value ?? '')?.isFinite == true) {
        _setAttribute(cell, 't', null);
        cell.children.add(
          XmlElement(XmlName('v'), [], [XmlText(source.value!)]),
        );
      } else {
        _setAttribute(cell, 't', 'inlineStr');
        cell.children.add(
          XmlElement(XmlName('is'), const [], [
            XmlElement(XmlName('t'), const [], [XmlText(source.value ?? '')]),
          ]),
        );
      }
      if (source.styleIndex > 0) {
        _setAttribute(cell, 's', '${source.styleIndex}');
      }
    });
  }

  String? _sharedString(String? raw) {
    final index = int.tryParse(raw ?? '');
    if (index == null || !_package.partNames.contains('xl/sharedStrings.xml')) {
      return raw;
    }
    final document = _readXml('xl/sharedStrings.xml');
    final strings = document.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'si')
        .toList();
    if (index < 0 || index >= strings.length) return raw;
    return strings[index].descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 't')
        .map((element) => element.innerText)
        .join();
  }

  // Public entry points retain instance dispatch; implementations are grouped by concern.
  String addSheet({String? name}) =>
      _SpreadsheetSheets(this).addSheet(name: name);

  void renameSheet(String part, String name) =>
      _SpreadsheetSheets(this).renameSheet(part, name);

  void deleteSheet(String part) => _SpreadsheetSheets(this).deleteSheet(part);

  void moveSheet(String part, int offset) =>
      _SpreadsheetSheets(this).moveSheet(part, offset);

  SpreadsheetCellStyle styleFor(String address) =>
      _SpreadsheetStyles(this).styleFor(address);

  List<SpreadsheetDrawingObject> get drawingObjects {
    if (!identical(_drawingCachePackage, _package) ||
        _drawingCacheRevision != _package.revision) {
      _drawingCache.clear();
      _drawingCachePackage = _package;
      _drawingCacheRevision = _package.revision;
    }
    return _SpreadsheetDrawings(this).drawingObjects;
  }

  /// Reads a chart's cached data from its package part for rendering/export.
  SpreadsheetChart? chartForPart(String part) =>
      _SpreadsheetDrawings(this)._readChart(part);

  /// Unique styles in a selection, scanning stored cells rather than expanding
  /// potentially million-row ranges. Unstored cells contribute the default.
  List<SpreadsheetCellStyle> stylesInRange(String range) {
    final bounds = _rangeBounds(range);
    final styles = <int, SpreadsheetCellStyle>{};
    var count = 0;
    for (final cell in _readXml(
      _sheetPart,
    ).descendants.whereType<XmlElement>()) {
      if (cell.name.local != 'c') continue;
      final address = cell.getAttribute('r');
      if (address == null) continue;
      final coordinate = _cellCoordinate(address);
      if (coordinate.column < bounds.first.column ||
          coordinate.column > bounds.last.column ||
          coordinate.row < bounds.first.row ||
          coordinate.row > bounds.last.row) {
        continue;
      }
      count++;
      final index = int.tryParse(cell.getAttribute('s') ?? '') ?? 0;
      styles.putIfAbsent(index, () => styleFor(address));
    }
    final area =
        (bounds.last.column - bounds.first.column + 1) *
        (bounds.last.row - bounds.first.row + 1);
    if (count < area) styles.putIfAbsent(0, () => const SpreadsheetCellStyle());
    return styles.values.toList();
  }

  void setCellStyle(String address, SpreadsheetCellStyle style) =>
      _SpreadsheetStyles(this).setCellStyle(address, style);

  void setColumnWidth(String column, double width) =>
      _SpreadsheetStyles(this).setColumnWidth(column, width);

  void setRowHeight(int row, double height) =>
      _SpreadsheetStyles(this).setRowHeight(row, height);

  void mergeCells(String range) => _SpreadsheetStyles(this).mergeCells(range);

  void unmergeCells(String range) =>
      _SpreadsheetStyles(this).unmergeCells(range);

  void setFreezePanes({int rows = 0, int columns = 0}) =>
      _SpreadsheetStyles(this).setFreezePanes(rows: rows, columns: columns);

  String copyRangeAsTsv(String range) =>
      _SpreadsheetRanges(this).copyRangeAsTsv(range);

  void pasteTsv(String address, String text) =>
      _SpreadsheetRanges(this).pasteTsv(address, text);

  void clearRange(String range) => _SpreadsheetRanges(this).clearRange(range);

  void fillDown(String range) => _SpreadsheetRanges(this).fillDown(range);

  void fillRight(String range) => _SpreadsheetRanges(this).fillRight(range);

  void copyRange(String source, String destination) =>
      _SpreadsheetRanges(this).copyRange(source, destination);

  void setCellStyleRange(String range, SpreadsheetCellStyle style) =>
      _SpreadsheetRanges(this).setCellStyleRange(range, style);

  void toggleRangeStyle(String range, String property) =>
      _SpreadsheetRanges(this).toggleRangeStyle(range, property);

  int findAndReplace(
    String query,
    String replacement, {
    bool matchCase = false,
    bool formulas = true,
  }) => _SpreadsheetRanges(this).findAndReplace(
    query,
    replacement,
    matchCase: matchCase,
    formulas: formulas,
  );

  void setAutoFilter(String range) =>
      _SpreadsheetRanges(this).setAutoFilter(range);

  void clearAutoFilter() => _SpreadsheetRanges(this).clearAutoFilter();

  void sortRange(String range, {int byColumn = 0, bool ascending = true}) =>
      _SpreadsheetRanges(
        this,
      ).sortRange(range, byColumn: byColumn, ascending: ascending);

  void recalculate() => _SpreadsheetCalculation(this).recalculate();

  Map<String, Set<String>> formulaDependencies() =>
      _SpreadsheetCalculation(this).formulaDependencies();

  Map<String, String> formulaErrors() =>
      _SpreadsheetCalculation(this).formulaErrors();

  void insertRows(int at, {int count = 1}) =>
      _SpreadsheetStructure(this).insertRows(at, count: count);

  void deleteRows(int at, {int count = 1}) =>
      _SpreadsheetStructure(this).deleteRows(at, count: count);

  void insertColumns(String column, {int count = 1}) =>
      _SpreadsheetStructure(this).insertColumns(column, count: count);

  void deleteColumns(String column, {int count = 1}) =>
      _SpreadsheetStructure(this).deleteColumns(column, count: count);

  String _emptySheetXml() {
    final rows = StringBuffer();
    for (var row = 1; row <= 30; row++) {
      rows.write('<row r="$row"></row>');
    }
    return '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>$rows</sheetData></worksheet>';
  }
}

String _addressPart(String value) {
  final bang = value.lastIndexOf('!');
  return bang < 0 ? value : value.substring(bang + 1);
}

String _unquoteSheet(String value) =>
    value.startsWith("'") && value.endsWith("'")
    ? value.substring(1, value.length - 1).replaceAll("''", "'")
    : value;

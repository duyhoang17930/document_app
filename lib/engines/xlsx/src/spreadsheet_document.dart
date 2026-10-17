import 'dart:convert';
import 'dart:typed_data';

import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:xml/xml.dart';

import 'formula_engine.dart';
import 'package:document_app/core/document_app_core.dart';

final class SpreadsheetCellEdit implements EditCommand {
  SpreadsheetCellEdit(
    this.document,
    this.part,
    this.address,
    this.before,
    this.after,
    this.rowExisted,
  );
  final SpreadsheetDocument document;
  final String part, address;
  final XmlElement? before, after;
  final bool rowExisted;
  @override
  void apply() => document._restoreCell(part, address, after, true);
  @override
  void undo() => document._restoreCell(part, address, before, rowExisted);
}

final class SpreadsheetPartEdit implements EditCommand {
  SpreadsheetPartEdit(
    this.document,
    this.changes,
    this.beforeSheet,
    this.afterSheet,
  );
  final SpreadsheetDocument document;
  final OoxmlChanges changes;
  final String beforeSheet, afterSheet;
  void _restore(Map<String, Uint8List?> parts, String sheet) {
    document.package.restoreParts(parts);
    document._sheetPart = sheet;
    document._invalidateDependencies();
  }

  @override
  void apply() => _restore(changes.after, afterSheet);
  @override
  void undo() => _restore(changes.before, beforeSheet);
}

final class SpreadsheetCell {
  const SpreadsheetCell({
    required this.address,
    this.value,
    this.formula,
    this.styleIndex = 0,
    this.isText = false,
  });

  final String address;
  final String? value;
  final String? formula;
  final int styleIndex;
  final bool isText;
}

final class SpreadsheetCellStyle {
  const SpreadsheetCellStyle({
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strikeThrough = false,
    this.fontSize,
    this.fontColor,
    this.fillColor,
    this.borderColor,
    this.borderStyle,
    this.horizontalAlignment,
    this.verticalAlignment,
    this.wrapText = false,
    this.numberFormat = 'general',
  });

  final bool bold;
  final bool italic;
  final bool underline;
  final bool strikeThrough;
  final double? fontSize;
  final String? fontColor;
  final String? fillColor;
  final String? borderColor;
  final String? borderStyle;
  final String? horizontalAlignment;
  final String? verticalAlignment;
  final bool wrapText;
  final String numberFormat;

  SpreadsheetCellStyle toggle(String property) => SpreadsheetCellStyle(
    bold: property == 'Bold' ? !bold : bold,
    italic: property == 'Italic' ? !italic : italic,
    underline: property == 'Underline' ? !underline : underline,
    strikeThrough: property == 'Strike' ? !strikeThrough : strikeThrough,
    fontSize: fontSize,
    fontColor: fontColor,
    fillColor: fillColor,
    borderColor: borderColor,
    borderStyle: borderStyle,
    horizontalAlignment: horizontalAlignment,
    verticalAlignment: verticalAlignment,
    wrapText: wrapText,
    numberFormat: numberFormat,
  );

  SpreadsheetCellStyle merge(SpreadsheetCellStyle update) {
    return SpreadsheetCellStyle(
      bold: bold || update.bold,
      italic: italic || update.italic,
      underline: underline || update.underline,
      strikeThrough: strikeThrough || update.strikeThrough,
      fontSize: update.fontSize ?? fontSize,
      fontColor: update.fontColor ?? fontColor,
      fillColor: update.fillColor ?? fillColor,
      borderColor: update.borderColor ?? borderColor,
      borderStyle: update.borderStyle ?? borderStyle,
      horizontalAlignment: update.horizontalAlignment ?? horizontalAlignment,
      verticalAlignment: update.verticalAlignment ?? verticalAlignment,
      wrapText: wrapText || update.wrapText,
      numberFormat: update.numberFormat == 'general'
          ? numberFormat
          : update.numberFormat,
    );
  }
}

final class SpreadsheetSheet {
  const SpreadsheetSheet({required this.part, required this.name});

  final String part;
  final String name;
}

final class _CellCoordinate {
  const _CellCoordinate({required this.column, required this.row});

  final int column;
  final int row;
}

final class _RangeBounds {
  const _RangeBounds({required this.first, required this.last});

  final _CellCoordinate first;
  final _CellCoordinate last;
}

/// XLSX model that patches worksheet XML in place.
///
/// The model intentionally never reconstructs the ZIP package. This keeps
/// images, drawings, styles, comments, and unknown OOXML parts intact while
/// editing the cells that the app understands.
final class SpreadsheetDocument {
  SpreadsheetDocument(OoxmlPackage package, {String? sheetPart})
    : _package = package,
      _sheetPart = sheetPart ?? _firstSheetPart(package) {
    _expandSharedFormulas();
  }

  void _expandSharedFormulas() {
    for (final part
        in _package.partNames
            .where((p) => RegExp(r'^xl/worksheets/[^/]+\.xml$').hasMatch(p))
            .toList()) {
      final xml = _package.readXml(part);
      final shared = xml
          .findAllElements('c')
          .where((c) => _attribute(_child(c, 'f'), 't') == 'shared')
          .toList();
      if (shared.isEmpty) continue;
      final anchors = <String, (String, String)>{};
      for (final cell in shared) {
        final formula = _child(cell, 'f')!;
        if (formula.innerText.isNotEmpty) {
          anchors[_attribute(formula, 'si')!] = (
            _attribute(cell, 'r')!,
            formula.innerText,
          );
        }
      }
      for (final cell in shared) {
        final formula = _child(cell, 'f')!;
        final anchor = anchors[_attribute(formula, 'si')];
        if (anchor == null) {
          throw const FormatException('Shared formula anchor is missing');
        }
        final address = _attribute(cell, 'r')!;
        formula.innerText = _formulaEngine.translateReferences(
          anchor.$2,
          rowDelta:
              int.parse(_rowPart(address)) - int.parse(_rowPart(anchor.$1)),
          columnDelta:
              _columnNumber(_columnPart(address)) -
              _columnNumber(_columnPart(anchor.$1)),
        );
        formula.attributes.removeWhere(
          (a) => {'t', 'si', 'ref'}.contains(a.name.local),
        );
      }
      _package.replacePart(part, utf8.encode(xml.toXmlString()));
    }
  }

  OoxmlPackage _package;
  String _sheetPart;
  final _formulaEngine = const SpreadsheetFormulaEngine();
  OoxmlPackage? _cachedPackage;
  int _cachedRevision = -1;
  final Map<String, XmlDocument> _readCache = {};
  final Map<String, Map<String, XmlElement>> _cellIndex = {};
  final Map<String, Map<int, XmlElement>> _rowIndex = {};

  // Private read-only views; mutations always go through OoxmlPackage.
  XmlDocument _readXml(String part) {
    if (!identical(_cachedPackage, _package) ||
        _cachedRevision != _package.revision) {
      _readCache.clear();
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
    if (!sheetParts.contains(_sheetPart)) {
      _sheetPart = _firstSheetPart(_package);
    }
  }

  void selectSheet(String partName) {
    if (sheetParts.contains(partName)) _sheetPart = partName;
  }

  String addSheet({String? name}) {
    final existing = sheetParts;
    var number = existing.length + 1;
    var part = 'xl/worksheets/sheet$number.xml';
    while (existing.contains(part)) {
      number += 1;
      part = 'xl/worksheets/sheet$number.xml';
    }
    _package.addPart(part, utf8.encode(_emptySheetXml()));
    _registerWorksheet(part, name ?? 'Sheet $number');
    _sheetPart = part;
    return part;
  }

  void renameSheet(String part, String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || !sheetParts.contains(part)) return;
    final oldName = sheets.firstWhere((sheet) => sheet.part == part).name;
    if (trimmed.length > 31 ||
        RegExp(r'[\\/\?\*\[\]:]').hasMatch(trimmed) ||
        sheets.any(
          (sheet) =>
              sheet.part != part &&
              sheet.name.toLowerCase() == trimmed.toLowerCase(),
        )) {
      throw const FormatException(
        'Use a unique sheet name of at most 31 characters without / \\ ? * [ ] :',
      );
    }
    for (final sheet in sheets) {
      _package.patchXml(sheet.part, (document) {
        for (final formula
            in document.descendants.whereType<XmlElement>().where(
              (e) => e.name.local == 'f',
            )) {
          formula.innerText = _formulaEngine.renameSheetReferences(
            formula.innerText,
            oldName,
            trimmed,
          );
        }
      });
    }
    _patchWorkbook((workbook, relationships) {
      final relationshipId = _relationshipIdForPart(part, _readRelationships());
      final sheet = workbook.descendants.whereType<XmlElement>().firstWhere(
        (element) =>
            element.name.local == 'sheet' &&
            _attribute(element, 'id') == relationshipId,
        orElse: () => XmlElement(XmlName('_missing')),
      );
      if (sheet.name.local == 'sheet') _setAttribute(sheet, 'name', trimmed);
    });
    recalculate();
  }

  void deleteSheet(String part) {
    if (sheetParts.length <= 1 || !sheetParts.contains(part)) return;
    final relationshipId = _relationshipIdForPart(part, _readRelationships());
    _package.removePart(part);
    _patchWorkbook((workbook, relationships) {
      final sheets = _child(workbook.rootElement, 'sheets');
      sheets?.children.removeWhere(
        (node) =>
            node is XmlElement &&
            node.name.local == 'sheet' &&
            _attribute(node, 'id') == relationshipId,
      );
      relationships?.rootElement.children.removeWhere(
        (node) =>
            node is XmlElement && _attribute(node, 'Id') == relationshipId,
      );
    });
    const contentTypesPart = '[Content_Types].xml';
    if (_package.partNames.contains(contentTypesPart)) {
      _package.patchXml(contentTypesPart, (document) {
        document.rootElement.children.removeWhere(
          (node) =>
              node is XmlElement && _attribute(node, 'PartName') == '/$part',
        );
      });
    }
    if (_sheetPart == part) _sheetPart = sheetParts.first;
  }

  void moveSheet(String part, int offset) {
    final current = sheetParts.indexOf(part);
    final target = current + offset;
    if (current < 0 || target < 0 || target >= sheetParts.length) return;
    _patchWorkbook((workbook, _) {
      final sheets = _child(workbook.rootElement, 'sheets');
      if (sheets == null) return;
      final nodes = sheets.children
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'sheet')
          .toList();
      if (current >= nodes.length || target >= nodes.length) return;
      final moving = nodes[current];
      sheets.children.remove(moving);
      final remaining = sheets.children
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'sheet')
          .toList();
      sheets.children.insert(
        target >= remaining.length ? remaining.length : target,
        moving,
      );
    });
  }

  SpreadsheetCell readCell(String address) {
    final reference = _resolveReference(address, _sheetPart);
    return _readCellInPart(reference.$1, reference.$2);
  }

  SpreadsheetCell _readCellInPart(String part, String address) {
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

  SpreadsheetCellStyle styleFor(String address) {
    final cell = readCell(address);
    const defaultStyle = SpreadsheetCellStyle();
    if (cell.styleIndex == 0 || !_package.partNames.contains('xl/styles.xml')) {
      return defaultStyle;
    }
    final styles = _readXml('xl/styles.xml');
    final root = styles.rootElement;
    final xfs = _child(root, 'cellXfs');
    final xf = xfs?.children
        .whereType<XmlElement>()
        .skip(cell.styleIndex)
        .firstOrNull;
    if (xf == null) return defaultStyle;
    final fontId = int.tryParse(_attribute(xf, 'fontId') ?? '') ?? 0;
    final fillId = int.tryParse(_attribute(xf, 'fillId') ?? '') ?? 0;
    final borderId = int.tryParse(_attribute(xf, 'borderId') ?? '') ?? 0;
    final fonts = _child(root, 'fonts');
    final fills = _child(root, 'fills');
    final borders = _child(root, 'borders');
    final font = fonts?.children
        .whereType<XmlElement>()
        .skip(fontId)
        .firstOrNull;
    final fill = fills?.children
        .whereType<XmlElement>()
        .skip(fillId)
        .firstOrNull;
    final border = borders?.children
        .whereType<XmlElement>()
        .skip(borderId)
        .firstOrNull;
    final fontColor = _descendant(font, 'color') == null
        ? null
        : _attribute(_descendant(font, 'color')!, 'rgb');
    final fillColor = _descendant(fill, 'fgColor') == null
        ? null
        : _attribute(_descendant(fill, 'fgColor')!, 'rgb');
    final alignment = _child(xf, 'alignment');
    final borderSide = border?.children.whereType<XmlElement>().firstWhere(
      (element) => _attribute(element, 'style') != null,
      orElse: () => XmlElement(XmlName('_missing')),
    );
    final numFmtId = int.tryParse(_attribute(xf, 'numFmtId') ?? '') ?? 0;
    return SpreadsheetCellStyle(
      bold: _child(font, 'b') != null,
      italic: _child(font, 'i') != null,
      underline: _child(font, 'u') != null,
      strikeThrough: _child(font, 'strike') != null,
      fontSize: double.tryParse(_attribute(_child(font, 'sz'), 'val') ?? ''),
      fontColor: fontColor,
      fillColor: fillColor,
      borderColor: _attribute(_descendant(borderSide, 'color'), 'rgb'),
      borderStyle: _attribute(borderSide, 'style'),
      horizontalAlignment: _attribute(alignment, 'horizontal'),
      verticalAlignment: _attribute(alignment, 'vertical'),
      wrapText: _attribute(alignment, 'wrapText') == '1',
      numberFormat: switch (numFmtId) {
        4 => 'number',
        10 => 'percent',
        14 => 'date',
        164 => 'currency',
        _ => 'general',
      },
    );
  }

  List<String> get mergedRanges =>
      _child(_readXml(_sheetPart).rootElement, 'mergeCells')?.childElements
          .where((e) => e.name.local == 'mergeCell')
          .map((e) => e.getAttribute('ref')!)
          .toList() ??
      const [];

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

  String displayValue(String address) {
    final value = readCell(address).value ?? '';
    final number = double.tryParse(value);
    if (number == null) return value;
    return switch (styleFor(address).numberFormat) {
      'number' => number.toStringAsFixed(2),
      'currency' => '\$${number.toStringAsFixed(2)}',
      'percent' => '${(number * 100).toStringAsFixed(2)}%',
      'date' => DateTime(
        1899,
        12,
        30,
      ).add(Duration(days: number.floor())).toIso8601String().split('T').first,
      _ => value,
    };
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
    final document = _readXml(_sheetPart);
    final col = _child(document.rootElement, 'cols')?.children
        .whereType<XmlElement>()
        .where(
          (element) =>
              element.name.local == 'col' &&
              (int.tryParse(_attribute(element, 'min') ?? '') ?? 0) <= index &&
              (int.tryParse(_attribute(element, 'max') ?? '') ?? 0) >= index,
        )
        .firstOrNull;
    final excelWidth = double.tryParse(_attribute(col, 'width') ?? '');
    return excelWidth == null ? 112 : (excelWidth * 7).clamp(72, 320);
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
    return double.tryParse(_attribute(rowElement, 'ht') ?? '') ?? 38;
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

  void _invalidateDependencies() {
    _dependencyRevision = -1;
  }

  void _ensureDependencies() {
    if (identical(_dependencyPackage, _package) &&
        _dependencyRevision == _package.revision) {
      return;
    }
    _dependencies = {};
    _dependents.clear();
    _dependenciesComplete = true;
    for (final sheet in sheets) {
      for (final cell
          in _readXml(sheet.part).descendants.whereType<XmlElement>().where(
            (e) => e.name.local == 'c' && _child(e, 'f') != null,
          )) {
        final address = _attribute(cell, 'r');
        if (address != null) {
          _updateDependency(
            '${sheet.part}!$address',
            _child(cell, 'f')!.innerText,
            sheet.part,
          );
        }
      }
    }
    _dependencyPackage = _package;
    _dependencyRevision = _package.revision;
  }

  void _updateDependency(String key, String? formula, String part) {
    for (final old in _dependencies.remove(key) ?? <String>{}) {
      _dependents[old]?.remove(key);
    }
    if (formula == null) return;
    final references = <String>{};
    try {
      if (RegExp(
        r'\b(INDIRECT|OFFSET)\s*\(',
        caseSensitive: false,
      ).hasMatch(formula)) {
        _dependenciesComplete = false;
      }
      for (final reference in _formulaEngine.references(formula)) {
        final ends = reference.split(':');
        references.addAll(
          _resolvedRangeAddresses(
            ends.first,
            ends.last,
            part,
          ).map((cell) => '${cell.$1}!${cell.$2}'),
        );
      }
    } catch (_) {
      _dependenciesComplete = false;
    }
    _dependencies[key] = references;
    for (final source in references) {
      _dependents.putIfAbsent(source, () => {}).add(key);
    }
  }

  void _recalculateAffected(String changed) {
    final affected = <String>{};
    final queue = <String>[changed];
    final visited = <String>{};
    while (queue.isNotEmpty) {
      final key = queue.removeLast();
      if (!visited.add(key)) continue;
      if (_dependencies.containsKey(key)) affected.add(key);
      queue.addAll(_dependents[key] ?? const <String>{});
    }
    _recalculateKeys(
      _dependenciesComplete ? affected : _dependencies.keys.toSet(),
    );
  }

  void recalculate() {
    _invalidateDependencies();
    _ensureDependencies();
    _recalculateKeys(_dependencies.keys.toSet());
  }

  void _recalculateKeys(Set<String> keys) {
    lastRecalculatedCells = Set.unmodifiable(keys);
    final memo = <String, Object>{};
    for (final key in _dependencies.keys.where((key) => !keys.contains(key))) {
      final ref = _resolveReference(key, _sheetPart);
      final cached = _readCellInPart(ref.$1, ref.$2).value;
      if (cached != null) {
        final node = _cachedCell(ref.$1, ref.$2);
        memo[key] = _attribute(node, 't') == 'b'
            ? _child(node, 'v')?.innerText == '1'
            : cached;
      }
    }
    final updates = <String, Map<String, Object>>{};
    for (final key in keys) {
      final ref = _resolveReference(key, _sheetPart);
      updates.putIfAbsent(ref.$1, () => {})[ref.$2] = _evaluateCell(
        key,
        <String>{},
        null,
        memo,
      );
    }
    for (final entry in updates.entries) {
      _package.patchXml(entry.key, (document) {
        final cells = {
          for (final cell in document.descendants.whereType<XmlElement>().where(
            (e) => e.name.local == 'c',
          ))
            _attribute(cell, 'r'): cell,
        };
        for (final update in entry.value.entries) {
          final cell = cells[update.key];
          if (cell == null) continue;
          final value = update.value is bool
              ? (update.value == true ? '1' : '0')
              : _formatValue(update.value);
          final cached = _child(cell, 'v') ?? _append(cell, 'v');
          cached.innerText = value;
          _setAttribute(
            cell,
            't',
            update.value is bool
                ? 'b'
                : value.startsWith('#')
                ? 'e'
                : num.tryParse(value) == null
                ? 'str'
                : null,
          );
        }
      });
    }
    _dependencyPackage = _package;
    _dependencyRevision = _package.revision;
  }

  Map<String, Set<String>> formulaDependencies() {
    final graph = <String, Set<String>>{};
    for (final sheet in sheets) {
      final document = _package.readXml(sheet.part);
      for (final cell in document.descendants.whereType<XmlElement>().where(
        (element) => element.name.local == 'c' && _child(element, 'f') != null,
      )) {
        final address = _attribute(cell, 'r');
        final formula = _child(cell, 'f')?.innerText;
        if (address == null || formula == null) continue;
        final key = '${sheet.part}!${_normalizeAddress(address)}';
        final dependencies = <String>{};
        for (final reference in _formulaEngine.references(formula)) {
          final range = reference.split(':');
          final start = _resolveReference(range.first, sheet.part);
          final end = _resolveReference(
            range.length > 1 ? range[1] : range.first,
            start.$1,
          );
          for (final item in _rangeAddresses(start.$2, end.$2)) {
            dependencies.add('${start.$1}!$item');
          }
        }
        graph[key] = dependencies;
      }
    }
    return graph;
  }

  Map<String, String> formulaErrors() {
    final errors = <String, String>{};
    for (final entry in formulaDependencies().keys) {
      final value = _evaluateCell(entry, <String>{});
      if (value is String && value.startsWith('#')) errors[entry] = value;
    }
    return errors;
  }

  String copyRangeAsTsv(String range) {
    final bounds = _rangeBounds(range);
    return [
      for (var row = bounds.first.row; row <= bounds.last.row; row++)
        [
          for (
            var column = bounds.first.column;
            column <= bounds.last.column;
            column++
          )
            _clipboardValue(
              _readCellInPart(_sheetPart, '${_columnName(column)}$row'),
            ),
        ].join('\t'),
    ].join('\n');
  }

  void pasteTsv(String address, String text) {
    final start = _cellCoordinate(address);
    final rows = text.replaceAll('\r', '').split('\n');
    for (var row = 0; row < rows.length; row++) {
      final values = rows[row].split('\t');
      for (var column = 0; column < values.length; column++) {
        final target =
            '${_columnName(start.column + column)}${start.row + row}';
        _writeCellValue(target, values[column]);
      }
    }
    recalculate();
  }

  void clearRange(String range) {
    final bounds = _rangeBounds(range);
    for (var row = bounds.first.row; row <= bounds.last.row; row++) {
      for (
        var column = bounds.first.column;
        column <= bounds.last.column;
        column++
      ) {
        _writeCellValue('${_columnName(column)}$row', '');
      }
    }
    recalculate();
  }

  void fillDown(String range) {
    final bounds = _rangeBounds(range);
    if (bounds.last.row <= bounds.first.row) return;
    _copyRange(
      _rangeText(
        bounds.first,
        _CellCoordinate(column: bounds.last.column, row: bounds.first.row),
      ),
      range,
    );
  }

  void fillRight(String range) {
    final bounds = _rangeBounds(range);
    if (bounds.last.column <= bounds.first.column) return;
    _copyRange(
      _rangeText(
        bounds.first,
        _CellCoordinate(column: bounds.first.column, row: bounds.last.row),
      ),
      range,
    );
  }

  void copyRange(String source, String destination) =>
      _copyRange(source, destination);

  void setCellStyleRange(String range, SpreadsheetCellStyle style) {
    _transformRangeStyle(range, (current) => current.merge(style));
  }

  void toggleRangeStyle(String range, String property) {
    _transformRangeStyle(range, (current) => current.toggle(property));
  }

  void _transformRangeStyle(
    String range,
    SpreadsheetCellStyle Function(SpreadsheetCellStyle) transform,
  ) {
    final bounds = _rangeBounds(range);
    final indices = <String, int>{};
    final transformed = <int, int>{};
    final sourceStyles = <String, int>{
      for (final cell
          in _package
              .readXml(_sheetPart)
              .descendants
              .whereType<XmlElement>()
              .where((element) => element.name.local == 'c'))
        if (cell.getAttribute('r') != null)
          cell.getAttribute('r')!:
              int.tryParse(cell.getAttribute('s') ?? '') ?? 0,
    };
    for (var row = bounds.first.row; row <= bounds.last.row; row++) {
      for (
        var column = bounds.first.column;
        column <= bounds.last.column;
        column++
      ) {
        final address = '${_columnName(column)}$row';
        indices[address] = transformed.putIfAbsent(
          sourceStyles[address] ?? 0,
          () => _ensureStyle(transform(styleFor(address))),
        );
      }
    }
    _package.patchXml(_sheetPart, (document) {
      for (var row = bounds.first.row; row <= bounds.last.row; row++) {
        for (
          var column = bounds.first.column;
          column <= bounds.last.column;
          column++
        ) {
          final cell = _ensureCell(document, '${_columnName(column)}$row');
          _setAttribute(cell, 's', '${indices['${_columnName(column)}$row']}');
        }
      }
    });
  }

  int findAndReplace(
    String query,
    String replacement, {
    bool matchCase = false,
    bool formulas = true,
  }) {
    if (query.isEmpty) return 0;
    var count = 0;
    final expression = RegExp(RegExp.escape(query), caseSensitive: matchCase);
    for (final sheet in sheets) {
      _package.patchXml(sheet.part, (document) {
        for (final cell in document.descendants.whereType<XmlElement>().where(
          (element) => element.name.local == 'c',
        )) {
          final formula = _child(cell, 'f');
          final text = formula?.innerText ?? _cellText(cell);
          if (text == null || (!formulas && formula != null)) continue;
          final updated = text.replaceAllMapped(expression, (_) {
            count++;
            return replacement;
          });
          if (updated == text) continue;
          if (formula != null) {
            formula.innerText = updated;
          } else {
            _removeChildren(cell, const {'v', 'is'});
            _setAttribute(cell, 't', 'inlineStr');
            cell.children.add(
              XmlElement(XmlName('is'), const [], [
                XmlElement(XmlName('t'), const [], [XmlText(updated)]),
              ]),
            );
          }
        }
      });
    }
    if (count > 0) recalculate();
    return count;
  }

  void setAutoFilter(String range) {
    _package.patchXml(_sheetPart, (document) {
      final filter =
          _child(document.rootElement, 'autoFilter') ??
          _insertBeforeSheetData(document.rootElement, 'autoFilter');
      _setAttribute(filter, 'ref', _normalizeRange(range));
    });
  }

  void clearAutoFilter() {
    _package.patchXml(_sheetPart, (document) {
      document.rootElement.children.removeWhere(
        (node) => node is XmlElement && node.name.local == 'autoFilter',
      );
    });
  }

  void sortRange(String range, {int byColumn = 0, bool ascending = true}) {
    final bounds = _rangeBounds(range);
    final width = bounds.last.column - bounds.first.column + 1;
    if (byColumn < 0 || byColumn >= width) return;
    final rows = [
      for (var row = bounds.first.row; row <= bounds.last.row; row++)
        [
          for (
            var column = bounds.first.column;
            column <= bounds.last.column;
            column++
          )
            _readCellInPart(_sheetPart, '${_columnName(column)}$row'),
        ],
    ];
    rows.sort((left, right) {
      final compared = _compareCellValues(
        left[byColumn].value,
        right[byColumn].value,
      );
      return ascending ? compared : -compared;
    });
    for (var row = 0; row < rows.length; row++) {
      for (var column = 0; column < width; column++) {
        _writeCell(
          '${_columnName(bounds.first.column + column)}${bounds.first.row + row}',
          rows[row][column],
        );
      }
    }
    recalculate();
  }

  void setCellStyle(String address, SpreadsheetCellStyle style) {
    final styleIndex = _ensureStyle(styleFor(address).merge(style));
    _package.patchXml(_sheetPart, (document) {
      final cell = _ensureCell(document, _normalizeAddress(address));
      _setAttribute(cell, 's', '$styleIndex');
    });
  }

  void setColumnWidth(String column, double width) {
    final normalized = column.replaceAll(r'$', '').toUpperCase();
    final index = _columnNumber(normalized) + 1;
    _package.patchXml(_sheetPart, (document) {
      final root = document.rootElement;
      final cols = _child(root, 'cols') ?? _insertBeforeSheetData(root, 'cols');
      final existing = cols.children.whereType<XmlElement>().firstWhere(
        (element) =>
            element.name.local == 'col' &&
            _attribute(element, 'min') == '$index' &&
            _attribute(element, 'max') == '$index',
        orElse: () => XmlElement(XmlName('_missing')),
      );
      final col = existing.name.local == 'col'
          ? existing
          : XmlElement(XmlName('col'));
      _setAttribute(col, 'min', '$index');
      _setAttribute(col, 'max', '$index');
      _setAttribute(col, 'width', width.toStringAsFixed(2));
      _setAttribute(col, 'customWidth', '1');
      if (existing.name.local != 'col') cols.children.add(col);
    });
  }

  void setRowHeight(int row, double height) {
    _package.patchXml(_sheetPart, (document) {
      final rowElement = _findRow(document, row) ?? _ensureRow(document, row);
      _setAttribute(rowElement, 'ht', height.toStringAsFixed(2));
      _setAttribute(rowElement, 'customHeight', '1');
    });
  }

  void mergeCells(String range) {
    final normalized = _normalizeRange(range);
    _package.patchXml(_sheetPart, (document) {
      final root = document.rootElement;
      final merges =
          _child(root, 'mergeCells') ?? XmlElement(XmlName('mergeCells'));
      if (_child(root, 'mergeCells') == null) root.children.add(merges);
      final exists = merges.children.whereType<XmlElement>().any(
        (element) => _attribute(element, 'ref') == normalized,
      );
      if (!exists) {
        merges.children.add(
          XmlElement(XmlName('mergeCell'), [
            XmlAttribute(XmlName('ref'), normalized),
          ]),
        );
      }
      _setAttribute(
        merges,
        'count',
        '${merges.children.whereType<XmlElement>().length}',
      );
    });
  }

  void unmergeCells(String range) {
    final selected = _rangeBounds(range);
    _package.patchXml(_sheetPart, (document) {
      final merges = _child(document.rootElement, 'mergeCells');
      if (merges == null) return;
      merges.children.removeWhere((node) {
        if (node is! XmlElement || node.name.local != 'mergeCell') return false;
        final bounds = _rangeBounds(_attribute(node, 'ref') ?? 'A1');
        return bounds.first.row <= selected.last.row &&
            bounds.last.row >= selected.first.row &&
            bounds.first.column <= selected.last.column &&
            bounds.last.column >= selected.first.column;
      });
      final count = merges.children.whereType<XmlElement>().length;
      if (count == 0) {
        merges.parent?.children.remove(merges);
      } else {
        _setAttribute(merges, 'count', '$count');
      }
    });
  }

  void insertRows(int at, {int count = 1}) => _shiftRows(at, count);
  void deleteRows(int at, {int count = 1}) => _shiftRows(at, -count);
  void insertColumns(String column, {int count = 1}) =>
      _shiftColumns(_columnNumber(column), count);
  void deleteColumns(String column, {int count = 1}) =>
      _shiftColumns(_columnNumber(column), -count);

  void setFreezePanes({int rows = 0, int columns = 0}) {
    _package.patchXml(_sheetPart, (document) {
      final root = document.rootElement;
      final views =
          _child(root, 'sheetViews') ?? XmlElement(XmlName('sheetViews'));
      if (_child(root, 'sheetViews') == null) root.children.insert(0, views);
      final view =
          _child(views, 'sheetView') ?? XmlElement(XmlName('sheetView'));
      if (_child(views, 'sheetView') == null) views.children.add(view);
      final pane = _child(view, 'pane') ?? XmlElement(XmlName('pane'));
      if (_child(view, 'pane') == null) view.children.add(pane);
      if (rows == 0 && columns == 0) {
        view.children.remove(pane);
        return;
      }
      _setAttribute(pane, 'ySplit', rows == 0 ? null : '$rows');
      _setAttribute(pane, 'xSplit', columns == 0 ? null : '$columns');
      _setAttribute(pane, 'topLeftCell', '${_columnName(columns)}${rows + 1}');
      _setAttribute(pane, 'state', 'frozen');
    });
  }

  Object _evaluateCell(
    String address,
    Set<String> stack, [
    String? fallbackPart,
    Map<String, Object>? memo,
  ]) {
    final reference = _resolveReference(address, fallbackPart ?? _sheetPart);
    final key = '${reference.$1}!${reference.$2}';
    if (memo?.containsKey(key) ?? false) return memo![key]!;
    if (!stack.add(key)) return '#CIRCULAR!';
    final cell = _readCellInPart(reference.$1, reference.$2);
    final formula = cell.formula;
    if (formula == null) {
      stack.remove(key);
      if (_attribute(_cachedCell(reference.$1, reference.$2), 't') == 'b') {
        return cell.value == '1';
      }
      return cell.value ?? '';
    }
    final result = _formulaEngine.evaluate(
      formula,
      readCell: (value) => _evaluateCell(value, stack, reference.$1, memo),
      readRange: (start, end) => [
        for (final item in _resolvedRangeAddresses(start, end, reference.$1))
          _evaluateCell('${item.$1}!${item.$2}', stack, null, memo),
      ],
    );
    stack.remove(key);
    memo?[key] = result;
    return result;
  }

  (String, String) _resolveReference(String reference, String fallbackPart) {
    final bang = reference.lastIndexOf('!');
    final address = _normalizeAddress(
      bang < 0 ? reference : reference.substring(bang + 1),
    );
    if (bang < 0) return (fallbackPart, address);
    final explicitPart = reference.substring(0, bang);
    if (_package.partNames.contains(explicitPart)) {
      return (explicitPart, address);
    }
    final sheetName = _unquoteSheet(explicitPart);
    final part = sheets
        .where((sheet) => sheet.name.toLowerCase() == sheetName.toLowerCase())
        .map((sheet) => sheet.part)
        .firstOrNull;
    if (part == null) throw const SpreadsheetFormulaError('#REF!');
    return (part, address);
  }

  List<(String, String)> _resolvedRangeAddresses(
    String start,
    String end,
    String fallbackPart,
  ) {
    final first = _resolveReference(start, fallbackPart);
    final last = _resolveReference(end, first.$1);
    return [
      for (final address in _rangeAddresses(first.$2, last.$2))
        (first.$1, address),
    ];
  }

  void _copyRange(String source, String destination) {
    final sourceBounds = _rangeBounds(source);
    final destinationBounds = _rangeBounds(destination);
    final sourceRows = sourceBounds.last.row - sourceBounds.first.row + 1;
    final sourceColumns =
        sourceBounds.last.column - sourceBounds.first.column + 1;
    final cells = [
      for (
        var row = sourceBounds.first.row;
        row <= sourceBounds.last.row;
        row++
      )
        [
          for (
            var column = sourceBounds.first.column;
            column <= sourceBounds.last.column;
            column++
          )
            _readCellInPart(_sheetPart, '${_columnName(column)}$row'),
        ],
    ];
    for (
      var row = destinationBounds.first.row;
      row <= destinationBounds.last.row;
      row++
    ) {
      for (
        var column = destinationBounds.first.column;
        column <= destinationBounds.last.column;
        column++
      ) {
        final sourceRow = (row - destinationBounds.first.row) % sourceRows;
        final sourceColumn =
            (column - destinationBounds.first.column) % sourceColumns;
        final cell = cells[sourceRow][sourceColumn];
        final rowDelta = row - (sourceBounds.first.row + sourceRow);
        final columnDelta = column - (sourceBounds.first.column + sourceColumn);
        _writeCell(
          '${_columnName(column)}$row',
          cell,
          rowDelta: rowDelta,
          columnDelta: columnDelta,
        );
      }
    }
    recalculate();
  }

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

  String _clipboardValue(SpreadsheetCell cell) =>
      cell.formula == null ? cell.value ?? '' : '=${cell.formula}';

  String? _cellText(XmlElement cell) {
    final type = _attribute(cell, 't');
    if (type == 'inlineStr') return _descendant(cell, 't')?.innerText;
    return _child(cell, 'v')?.innerText;
  }

  int _compareCellValues(String? left, String? right) {
    final a = double.tryParse(left ?? '');
    final b = double.tryParse(right ?? '');
    if (a != null && b != null) return a.compareTo(b);
    return (left ?? '').toLowerCase().compareTo((right ?? '').toLowerCase());
  }

  _RangeBounds _rangeBounds(String range) {
    final parts = range.split(':');
    final first = _cellCoordinate(parts.first);
    final last = _cellCoordinate(parts.length > 1 ? parts[1] : parts.first);
    return _RangeBounds(
      first: _CellCoordinate(
        column: first.column < last.column ? first.column : last.column,
        row: first.row < last.row ? first.row : last.row,
      ),
      last: _CellCoordinate(
        column: first.column > last.column ? first.column : last.column,
        row: first.row > last.row ? first.row : last.row,
      ),
    );
  }

  _CellCoordinate _cellCoordinate(String address) {
    final normalized = _normalizeAddress(address);
    return _CellCoordinate(
      column: _columnNumber(_columnPart(normalized)),
      row: int.tryParse(_rowPart(normalized)) ?? 1,
    );
  }

  String _rangeText(_CellCoordinate first, _CellCoordinate last) =>
      '${_columnName(first.column)}${first.row}:${_columnName(last.column)}${last.row}';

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

  int _ensureStyle(SpreadsheetCellStyle style) {
    const stylesPart = 'xl/styles.xml';
    if (!_package.partNames.contains(stylesPart)) {
      _package.addPart(
        stylesPart,
        utf8.encode(
          '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<fonts count="1"><font><sz val="11"/><name val="Calibri"/></font></fonts>'
          '<fills count="1"><fill><patternFill patternType="none"/></fill></fills>'
          '<borders count="1"><border/></borders>'
          '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
          '<cellXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellXfs>'
          '</styleSheet>',
        ),
      );
    }
    var result = 0;
    _package.patchXml(stylesPart, (document) {
      final root = document.rootElement;
      final fonts = _child(root, 'fonts') ?? _append(root, 'fonts');
      final fills = _child(root, 'fills') ?? _append(root, 'fills');
      final borders = _child(root, 'borders') ?? _append(root, 'borders');
      final xfs = _child(root, 'cellXfs') ?? _append(root, 'cellXfs');
      if (style.numberFormat.toLowerCase() == 'currency') {
        final numFmts = _child(root, 'numFmts') ?? _append(root, 'numFmts');
        final hasCurrency = numFmts.children.whereType<XmlElement>().any(
          (element) => _attribute(element, 'numFmtId') == '164',
        );
        if (!hasCurrency) {
          numFmts.children.add(
            XmlElement(XmlName('numFmt'), [
              XmlAttribute(XmlName('numFmtId'), '164'),
              XmlAttribute(XmlName('formatCode'), r'\$#,##0.00'),
            ]),
          );
          _setAttribute(
            numFmts,
            'count',
            '${numFmts.children.whereType<XmlElement>().length}',
          );
        }
      }
      final fontId = fonts.children.whereType<XmlElement>().length;
      final font = XmlElement(XmlName('font'));
      if (style.bold) font.children.add(XmlElement(XmlName('b')));
      if (style.italic) font.children.add(XmlElement(XmlName('i')));
      if (style.underline) font.children.add(XmlElement(XmlName('u')));
      if (style.strikeThrough) font.children.add(XmlElement(XmlName('strike')));
      if (style.fontSize != null) {
        font.children.add(
          XmlElement(XmlName('sz'), [
            XmlAttribute(XmlName('val'), '${style.fontSize}'),
          ]),
        );
      }
      if (style.fontColor != null) {
        font.children.add(
          XmlElement(XmlName('color'), [
            XmlAttribute(XmlName('rgb'), _argb(style.fontColor!)),
          ]),
        );
      }
      fonts.children.add(font);
      final fillId = fills.children.whereType<XmlElement>().length;
      final fill = XmlElement(XmlName('fill'));
      final pattern = XmlElement(XmlName('patternFill'), [
        XmlAttribute(
          XmlName('patternType'),
          style.fillColor == null ? 'none' : 'solid',
        ),
      ]);
      if (style.fillColor != null) {
        pattern.children.add(
          XmlElement(XmlName('fgColor'), [
            XmlAttribute(XmlName('rgb'), _argb(style.fillColor!)),
          ]),
        );
      }
      fill.children.add(pattern);
      fills.children.add(fill);
      final borderId = borders.children.whereType<XmlElement>().length;
      final border = XmlElement(XmlName('border'));
      for (final sideName in const ['left', 'right', 'top', 'bottom']) {
        final side = XmlElement(XmlName(sideName));
        if (style.borderStyle != null) {
          _setAttribute(side, 'style', style.borderStyle);
          if (style.borderColor != null) {
            side.children.add(
              XmlElement(XmlName('color'), [
                XmlAttribute(XmlName('rgb'), _argb(style.borderColor!)),
              ]),
            );
          }
        }
        border.children.add(side);
      }
      border.children.add(XmlElement(XmlName('diagonal')));
      borders.children.add(border);
      final xfIndex = xfs.children.whereType<XmlElement>().length;
      final xf = XmlElement(XmlName('xf'), [
        XmlAttribute(
          XmlName('numFmtId'),
          '${_numberFormatId(style.numberFormat)}',
        ),
        XmlAttribute(XmlName('fontId'), '$fontId'),
        XmlAttribute(XmlName('fillId'), '$fillId'),
        XmlAttribute(XmlName('borderId'), '$borderId'),
        XmlAttribute(XmlName('applyFont'), '1'),
        XmlAttribute(XmlName('applyFill'), '1'),
      ]);
      if (style.horizontalAlignment != null ||
          style.verticalAlignment != null ||
          style.wrapText) {
        final alignment = XmlElement(XmlName('alignment'));
        _setAttribute(alignment, 'horizontal', style.horizontalAlignment);
        _setAttribute(alignment, 'vertical', style.verticalAlignment);
        if (style.wrapText) _setAttribute(alignment, 'wrapText', '1');
        xf.children.add(alignment);
      }
      xfs.children.add(xf);
      _setAttribute(fonts, 'count', '${fontId + 1}');
      _setAttribute(fills, 'count', '${fillId + 1}');
      _setAttribute(borders, 'count', '${borderId + 1}');
      _setAttribute(xfs, 'count', '${xfIndex + 1}');
      result = xfIndex;
    });
    return result;
  }

  void _shiftRows(int at, int delta) {
    if (at < 1 || delta == 0) return;
    _package.patchXml(_sheetPart, (document) {
      for (final row
          in document.descendants
              .whereType<XmlElement>()
              .where((element) => element.name.local == 'row')
              .toList()
              .reversed) {
        final rowNumber = int.tryParse(_attribute(row, 'r') ?? '');
        if (rowNumber == null || rowNumber < at) continue;
        final next = rowNumber + delta;
        if (next < at) {
          row.parent?.children.remove(row);
          continue;
        }
        _setAttribute(row, 'r', '$next');
        for (final cell in row.children.whereType<XmlElement>().where(
          (element) => element.name.local == 'c',
        )) {
          final address = _attribute(cell, 'r');
          if (address != null) {
            _setAttribute(cell, 'r', _shiftAddress(address, delta, true));
          }
        }
      }
      _updateRangeAttributes(
        document,
        (address) => _shiftRangeReference(address, delta, at, row: true),
      );
    });
    _rewriteFormulaReferences(
      rowDelta: delta,
      rowAt: at,
      targetPart: _sheetPart,
    );
    recalculate();
  }

  void _shiftColumns(int at, int delta) {
    if (at < 0 || delta == 0) return;
    _package.patchXml(_sheetPart, (document) {
      for (final cell
          in document.descendants
              .whereType<XmlElement>()
              .where((element) => element.name.local == 'c')
              .toList()
              .reversed) {
        final address = _attribute(cell, 'r');
        if (address == null) continue;
        final column = _columnNumber(_columnPart(address));
        if (column < at) continue;
        final next = column + delta;
        if (next < at) {
          cell.parent?.children.remove(cell);
        } else {
          _setAttribute(cell, 'r', '${_columnName(next)}${_rowPart(address)}');
        }
      }
      final cols = _child(document.rootElement, 'cols');
      for (final col in cols?.childElements.toList() ?? <XmlElement>[]) {
        final first = int.tryParse(_attribute(col, 'min') ?? '');
        final last = int.tryParse(_attribute(col, 'max') ?? '');
        if (first == null || last == null) continue;
        final shifted = _shiftRangeReference(
          '${_columnName(first - 1)}1:${_columnName(last - 1)}1',
          delta,
          at,
          row: false,
        );
        if (shifted == '#REF!') {
          cols!.children.remove(col);
          continue;
        }
        final ends = shifted.split(':');
        _setAttribute(
          col,
          'min',
          '${_columnNumber(_columnPart(ends.first)) + 1}',
        );
        _setAttribute(
          col,
          'max',
          '${_columnNumber(_columnPart(ends.last)) + 1}',
        );
      }
      _updateRangeAttributes(
        document,
        (address) => _shiftRangeReference(address, delta, at, row: false),
      );
    });
    _rewriteFormulaReferences(
      columnDelta: delta,
      columnAt: at,
      targetPart: _sheetPart,
    );
    recalculate();
  }

  void _rewriteFormulaReferences({
    int rowDelta = 0,
    int columnDelta = 0,
    required String targetPart,
    int? rowAt,
    int? columnAt,
  }) {
    for (final sheet in sheets) {
      _package.patchXml(sheet.part, (document) {
        for (final cell in document.descendants.whereType<XmlElement>().where(
          (element) =>
              element.name.local == 'c' && _child(element, 'f') != null,
        )) {
          final formula = _child(cell, 'f');
          if (formula == null) continue;
          formula.innerText = _formulaEngine.translateReferences(
            formula.innerText,
            rowDelta: rowDelta,
            columnDelta: columnDelta,
            rowAt: rowAt,
            columnAt: columnAt,
            shouldShift: (sheetName) {
              if (sheetName == null) return sheet.part == targetPart;
              final resolved = sheets
                  .where(
                    (item) =>
                        item.name.toLowerCase() == sheetName.toLowerCase(),
                  )
                  .map((item) => item.part)
                  .firstOrNull;
              return resolved == targetPart;
            },
          );
        }
      });
    }
  }

  void _updateRangeAttributes(
    XmlDocument document,
    String Function(String value) transform,
  ) {
    for (final element
        in document.descendants.whereType<XmlElement>().toList()) {
      if (const {
        'dimension',
        'mergeCell',
        'autoFilter',
      }.contains(element.name.local)) {
        final reference = _attribute(element, 'ref');
        if (reference == null) continue;
        final next = transform(reference);
        if (next == '#REF!') {
          if (element.name.local == 'dimension') {
            _setAttribute(element, 'ref', 'A1');
          } else {
            element.parent?.children.remove(element);
          }
        } else {
          _setAttribute(element, 'ref', next);
        }
      }
      final sqref = _attribute(element, 'sqref');
      if (sqref != null) {
        final shifted = sqref
            .split(RegExp(r'\s+'))
            .map(transform)
            .where((r) => r != '#REF!')
            .join(' ');
        if (shifted.isEmpty) {
          element.parent?.children.remove(element);
        } else {
          _setAttribute(element, 'sqref', shifted);
        }
      }
    }
    final merges = _child(document.rootElement, 'mergeCells');
    if (merges != null) {
      _setAttribute(merges, 'count', '${merges.childElements.length}');
    }
  }

  List<SpreadsheetSheet> _readSheets() {
    const workbookPart = 'xl/workbook.xml';
    if (!_package.partNames.contains(workbookPart)) {
      final parts =
          _package.partNames
              .where(
                (name) =>
                    RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(name),
              )
              .toList()
            ..sort();
      return [
        for (final part in parts)
          SpreadsheetSheet(part: part, name: _fallbackName(part)),
      ];
    }
    final workbook = _readXml(workbookPart);
    final relationships = _readRelationships();
    final sheets = _child(workbook.rootElement, 'sheets');
    if (sheets == null) return const [];
    return [
      for (final sheet in sheets.children.whereType<XmlElement>().where(
        (element) => element.name.local == 'sheet',
      ))
        if (_partForRelationship(_attribute(sheet, 'id'), relationships)
            case final part?)
          SpreadsheetSheet(
            part: part,
            name: _attribute(sheet, 'name') ?? _fallbackName(part),
          ),
    ];
  }

  Map<String, String> _readRelationships() {
    const relPart = 'xl/_rels/workbook.xml.rels';
    if (!_package.partNames.contains(relPart)) return const {};
    final document = _readXml(relPart);
    return {
      for (final relation
          in document.rootElement.children.whereType<XmlElement>())
        if (relation.name.local == 'Relationship')
          if (_attribute(relation, 'Id') != null &&
              _attribute(relation, 'Target') != null)
            _attribute(relation, 'Id')!: _relationshipTarget(
              _attribute(relation, 'Target')!,
            ),
    };
  }

  void _registerWorksheet(String part, String name) {
    const workbookPart = 'xl/workbook.xml';
    const relPart = 'xl/_rels/workbook.xml.rels';
    if (!_package.partNames.contains(workbookPart) ||
        !_package.partNames.contains(relPart)) {
      return;
    }
    final relationships = _readRelationships();
    var id = 1;
    while (relationships.containsKey('rId$id')) {
      id += 1;
    }
    final relationshipId = 'rId$id';
    _package.patchXml(relPart, (document) {
      document.rootElement.children.add(
        XmlElement(XmlName('Relationship'), [
          XmlAttribute(XmlName('Id'), relationshipId),
          XmlAttribute(
            XmlName('Type'),
            'http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet',
          ),
          XmlAttribute(XmlName('Target'), part.replaceFirst('xl/', '')),
        ]),
      );
    });
    _package.patchXml(workbookPart, (document) {
      final sheets =
          _child(document.rootElement, 'sheets') ??
          _append(document.rootElement, 'sheets');
      sheets.children.add(
        XmlElement(XmlName('sheet'), [
          XmlAttribute(XmlName('name'), name),
          XmlAttribute(XmlName('sheetId'), '${sheetParts.length + 1}'),
          XmlAttribute(XmlName('r:id'), relationshipId),
        ]),
      );
    });
    const contentTypesPart = '[Content_Types].xml';
    if (_package.partNames.contains(contentTypesPart)) {
      _package.patchXml(contentTypesPart, (document) {
        final exists = document.rootElement.children
            .whereType<XmlElement>()
            .any(
              (element) =>
                  element.name.local == 'Override' &&
                  _attribute(element, 'PartName') == '/$part',
            );
        if (!exists) {
          document.rootElement.children.add(
            XmlElement(XmlName('Override'), [
              XmlAttribute(XmlName('PartName'), '/$part'),
              XmlAttribute(
                XmlName('ContentType'),
                'application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml',
              ),
            ]),
          );
        }
      });
    }
  }

  void _patchWorkbook(
    void Function(XmlDocument workbook, XmlDocument? relationships) patch,
  ) {
    const workbookPart = 'xl/workbook.xml';
    final workbook = _package.partNames.contains(workbookPart)
        ? _package.readXml(workbookPart)
        : XmlDocument(<XmlNode>[XmlElement(XmlName('workbook'))]);
    final relationships =
        _package.partNames.contains('xl/_rels/workbook.xml.rels')
        ? _package.readXml('xl/_rels/workbook.xml.rels')
        : null;
    patch(workbook, relationships);
    if (_package.partNames.contains(workbookPart)) {
      _package.replacePart(
        workbookPart,
        utf8.encode(workbook.toXmlString(pretty: false)),
      );
    }
    if (relationships != null) {
      _package.replacePart(
        'xl/_rels/workbook.xml.rels',
        utf8.encode(relationships.toXmlString(pretty: false)),
      );
    }
  }

  String? _relationshipIdForPart(
    String part,
    Map<String, String> relationships,
  ) => relationships.entries
      .where((entry) => entry.value == part)
      .map((entry) => entry.key)
      .firstOrNull;
  String? _partForRelationship(String? id, Map<String, String> relationships) =>
      id == null ? null : relationships[id];

  static String _firstSheetPart(OoxmlPackage package) =>
      package.partNames
          .where(
            (name) => RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(name),
          )
          .toList()
          .cast<String>()
          .firstOrNull ??
      'xl/worksheets/sheet1.xml';

  static XmlElement? _findCell(XmlDocument document, String address) => document
      .descendants
      .whereType<XmlElement>()
      .where(
        (element) =>
            element.name.local == 'c' && _attribute(element, 'r') == address,
      )
      .firstOrNull;
  static XmlElement? _child(XmlElement? element, String localName) => element
      ?.children
      .whereType<XmlElement>()
      .where((child) => child.name.local == localName)
      .firstOrNull;

  static XmlElement? _descendant(XmlElement? element, String localName) =>
      element?.descendants
          .whereType<XmlElement>()
          .where((child) => child.name.local == localName)
          .firstOrNull;
  static XmlElement _append(XmlElement parent, String name) {
    final child = XmlElement(XmlName(name));
    parent.children.add(child);
    return child;
  }

  static XmlElement _ensureCell(XmlDocument document, String address) {
    final existing = _findCell(document, address);
    if (existing != null) return existing;
    final row =
        _findRow(document, int.parse(_rowPart(address))) ??
        _ensureRow(document, int.parse(_rowPart(address)));
    final cell = XmlElement(XmlName('c'), [
      XmlAttribute(XmlName('r'), address),
    ]);
    row.children.add(cell);
    return cell;
  }

  static XmlElement _ensureRow(XmlDocument document, int row) {
    final sheetData =
        _child(document.rootElement, 'sheetData') ??
        _append(document.rootElement, 'sheetData');
    final element = XmlElement(XmlName('row'), [
      XmlAttribute(XmlName('r'), '$row'),
    ]);
    sheetData.children.add(element);
    return element;
  }

  static XmlElement? _findRow(XmlDocument document, int row) => document
      .descendants
      .whereType<XmlElement>()
      .where(
        (element) =>
            element.name.local == 'row' && _attribute(element, 'r') == '$row',
      )
      .firstOrNull;
  static XmlElement _insertBeforeSheetData(XmlElement root, String name) {
    final element = XmlElement(XmlName(name));
    final index = root.children.indexWhere(
      (node) => node is XmlElement && node.name.local == 'sheetData',
    );
    if (index < 0) {
      root.children.add(element);
    } else {
      root.children.insert(index, element);
    }
    return element;
  }

  static void _removeChildren(XmlElement parent, Set<String> names) =>
      parent.children.removeWhere(
        (node) => node is XmlElement && names.contains(node.name.local),
      );
  static String? _attribute(XmlElement? element, String localName) => element
      ?.attributes
      .where((attribute) => attribute.name.local == localName)
      .map((attribute) => attribute.value)
      .firstOrNull;
  static void _setAttribute(
    XmlElement element,
    String localName,
    String? value,
  ) {
    final attribute = element.attributes
        .where((item) => item.name.local == localName)
        .firstOrNull;
    if (value == null) {
      if (attribute != null) element.attributes.remove(attribute);
      return;
    }
    if (attribute != null) {
      attribute.value = value;
    } else {
      element.attributes.add(XmlAttribute(XmlName(localName), value));
    }
  }

  static String _normalizeAddress(String address) =>
      address.replaceAll(r'$', '').toUpperCase();
  static String _normalizeRange(String range) {
    final parts = range.split(':');
    return parts.length == 2
        ? '${_normalizeAddress(parts[0])}:${_normalizeAddress(parts[1])}'
        : _normalizeAddress(range);
  }

  static String _columnPart(String address) =>
      RegExp(r'^[A-Za-z]+').firstMatch(address)?.group(0) ?? 'A';
  static String _rowPart(String address) =>
      RegExp(r'[0-9]+$').firstMatch(address)?.group(0) ?? '1';
  static int _columnNumber(String column) {
    var result = 0;
    for (final char in column.replaceAll(r'$', '').toUpperCase().codeUnits) {
      result = result * 26 + char - 64;
    }
    return result - 1;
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

  static List<String> _rangeAddresses(String start, String end) {
    final startColumn = _columnNumber(_columnPart(start));
    final endColumn = _columnNumber(_columnPart(end));
    final startRow = int.parse(_rowPart(start));
    final endRow = int.parse(_rowPart(end));
    return [
      for (var row = startRow; row <= endRow; row++)
        for (var column = startColumn; column <= endColumn; column++)
          '${_columnName(column)}$row',
    ];
  }

  static String _shiftAddress(String address, int delta, bool row) => row
      ? '${_columnPart(address)}${int.parse(_rowPart(address)) + delta}'
      : '${_columnName(_columnNumber(_columnPart(address)) + delta)}${_rowPart(address)}';

  static String _shiftRangeReference(
    String range,
    int delta,
    int at, {
    required bool row,
  }) {
    return const SpreadsheetFormulaEngine().translateReferences(
      range,
      rowDelta: row ? delta : 0,
      columnDelta: row ? 0 : delta,
      rowAt: row ? at : null,
      columnAt: row ? null : at,
    );
  }

  static String _formatValue(Object value) =>
      value is double && value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toString();
  static String _fallbackName(String part) =>
      'Sheet ${RegExp(r'sheet(\d+)\.xml$').firstMatch(part)?.group(1) ?? '?'}';
  static String _relationshipTarget(String target) {
    final normalized = target.replaceAll('\\', '/');
    return normalized.startsWith('/')
        ? normalized.substring(1)
        : 'xl/$normalized';
  }

  static String _argb(String color) {
    final value = color.replaceAll('#', '').toUpperCase();
    return value.length == 6 ? 'FF$value' : value;
  }

  static int _numberFormatId(String format) => switch (format.toLowerCase()) {
    'number' => 4,
    'currency' => 164,
    'percent' => 10,
    'date' => 14,
    _ => 0,
  };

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

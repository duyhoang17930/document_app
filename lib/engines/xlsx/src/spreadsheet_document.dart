import 'dart:convert';
import 'dart:typed_data';

import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:xml/xml.dart';

import 'formula_engine.dart';

final class SpreadsheetCell {
  const SpreadsheetCell({
    required this.address,
    this.value,
    this.formula,
    this.styleIndex = 0,
  });

  final String address;
  final String? value;
  final String? formula;
  final int styleIndex;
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
    this.horizontalAlignment,
    this.verticalAlignment,
    this.numberFormat = 'general',
  });

  final bool bold;
  final bool italic;
  final bool underline;
  final bool strikeThrough;
  final double? fontSize;
  final String? fontColor;
  final String? fillColor;
  final String? horizontalAlignment;
  final String? verticalAlignment;
  final String numberFormat;

  SpreadsheetCellStyle merge(SpreadsheetCellStyle update) {
    return SpreadsheetCellStyle(
      bold: bold || update.bold,
      italic: italic || update.italic,
      underline: underline || update.underline,
      strikeThrough: strikeThrough || update.strikeThrough,
      fontSize: update.fontSize ?? fontSize,
      fontColor: update.fontColor ?? fontColor,
      fillColor: update.fillColor ?? fillColor,
      horizontalAlignment:
          update.horizontalAlignment ?? horizontalAlignment,
      verticalAlignment: update.verticalAlignment ?? verticalAlignment,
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

/// XLSX model that patches worksheet XML in place.
///
/// The model intentionally never reconstructs the ZIP package. This keeps
/// images, drawings, styles, comments, and unknown OOXML parts intact while
/// editing the cells that the app understands.
final class SpreadsheetDocument {
  SpreadsheetDocument(OoxmlPackage package, {String? sheetPart})
    : _package = package,
      _sheetPart = sheetPart ?? _firstSheetPart(package);

  OoxmlPackage _package;
  String _sheetPart;
  final _formulaEngine = const SpreadsheetFormulaEngine();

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
    final normalized = _normalizeAddress(address);
    final cell = _findCell(_package.readXml(_sheetPart), normalized);
    if (cell == null) return SpreadsheetCell(address: normalized);
    final type = _attribute(cell, 't');
    final raw = _child(cell, 'v')?.innerText;
    final value = type == 's'
        ? _sharedString(raw)
        : (type == 'inlineStr' ? _descendant(cell, 't')?.innerText : raw);
    return SpreadsheetCell(
      address: normalized,
      value: value,
      formula: _child(cell, 'f')?.innerText,
      styleIndex: int.tryParse(_attribute(cell, 's') ?? '') ?? 0,
    );
  }

  SpreadsheetCellStyle styleFor(String address) {
    final cell = readCell(address);
    const defaultStyle = SpreadsheetCellStyle();
    if (cell.styleIndex == 0 || !_package.partNames.contains('xl/styles.xml')) {
      return defaultStyle;
    }
    final styles = _package.readXml('xl/styles.xml');
    final root = styles.rootElement;
    final xfs = _child(root, 'cellXfs');
    final xf = xfs?.children
        .whereType<XmlElement>()
        .skip(cell.styleIndex)
        .firstOrNull;
    if (xf == null) return defaultStyle;
    final fontId = int.tryParse(_attribute(xf, 'fontId') ?? '') ?? 0;
    final fillId = int.tryParse(_attribute(xf, 'fillId') ?? '') ?? 0;
    final fonts = _child(root, 'fonts');
    final fills = _child(root, 'fills');
    final font = fonts?.children
        .whereType<XmlElement>()
        .skip(fontId)
        .firstOrNull;
    final fill = fills?.children
        .whereType<XmlElement>()
        .skip(fillId)
        .firstOrNull;
    final fontColor = _descendant(font, 'color') == null
        ? null
        : _attribute(_descendant(font, 'color')!, 'rgb');
    final fillColor = _descendant(fill, 'fgColor') == null
        ? null
        : _attribute(_descendant(fill, 'fgColor')!, 'rgb');
    final alignment = _child(xf, 'alignment');
    final numFmtId = int.tryParse(_attribute(xf, 'numFmtId') ?? '') ?? 0;
    return SpreadsheetCellStyle(
      bold: _child(font, 'b') != null,
      italic: _child(font, 'i') != null,
      underline: _child(font, 'u') != null,
      strikeThrough: _child(font, 'strike') != null,
      fontSize: double.tryParse(_attribute(_child(font, 'sz'), 'val') ?? ''),
      fontColor: fontColor,
      fillColor: fillColor,
      horizontalAlignment: _attribute(alignment, 'horizontal'),
      verticalAlignment: _attribute(alignment, 'vertical'),
      numberFormat: switch (numFmtId) {
        4 => 'number',
        10 => 'percent',
        14 => 'date',
        164 => 'currency',
        _ => 'general',
      },
    );
  }

  double columnWidth(String column) {
    final index = _columnNumber(column) + 1;
    final document = _package.readXml(_sheetPart);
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
    final document = _package.readXml(_sheetPart);
    final rowElement = _findRow(document, row);
    return double.tryParse(_attribute(rowElement, 'ht') ?? '') ?? 38;
  }

  void setText(String address, String value) {
    final normalized = _normalizeAddress(address);
    _package.patchXml(_sheetPart, (document) {
      final cell = _ensureCell(document, normalized);
      _removeChildren(cell, const {'f', 'v', 'is'});
      _setAttribute(cell, 't', 'inlineStr');
      cell.children.add(
        XmlElement(XmlName('is'), const <XmlAttribute>[], <XmlNode>[
          XmlElement(XmlName('t'), const <XmlAttribute>[], [XmlText(value)]),
        ]),
      );
    });
  }

  void setFormula(String address, String formula) {
    final normalized = _normalizeAddress(address);
    final clean = formula.startsWith('=') ? formula.substring(1) : formula;
    _package.patchXml(_sheetPart, (document) {
      final cell = _ensureCell(document, normalized);
      _removeChildren(cell, const {'t', 'is', 'v'});
      _setAttribute(cell, 't', null);
      cell.children.add(
        XmlElement(XmlName('f'), const <XmlAttribute>[], [XmlText(clean)]),
      );
      cell.children.add(
        XmlElement(XmlName('v'), const <XmlAttribute>[], [XmlText('0')]),
      );
    });
    recalculate();
  }

  void recalculate() {
    final document = _package.readXml(_sheetPart);
    final formulas = [
      for (final element in document.descendants.whereType<XmlElement>())
        if (element.name.local == 'c' && _child(element, 'f') != null)
          _attribute(element, 'r'),
    ].whereType<String>().toList();
    for (final address in formulas) {
      final value = _evaluateCell(address, <String>{});
      _package.patchXml(_sheetPart, (current) {
        final cell = _findCell(current, address);
        if (cell == null) return;
        final cached = _child(cell, 'v');
        final text = _formatValue(value);
        if (cached == null) {
          cell.children.add(
            XmlElement(XmlName('v'), const <XmlAttribute>[], [XmlText(text)]),
          );
        } else {
          cached.innerText = text;
        }
      });
    }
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

  Object _evaluateCell(String address, Set<String> stack) {
    final normalized = _normalizeAddress(address);
    if (!stack.add(normalized)) return '#REF!';
    final cell = readCell(normalized);
    final formula = cell.formula;
    if (formula == null) {
      stack.remove(normalized);
      return cell.value ?? '';
    }
    final result = _formulaEngine.evaluate(
      formula,
      readCell: (reference) => _evaluateCell(reference, stack),
      readRange: (start, end) => [
        for (final reference in _rangeAddresses(start, end))
          _evaluateCell(reference, stack),
      ],
    );
    stack.remove(normalized);
    return result;
  }

  String? _sharedString(String? raw) {
    final index = int.tryParse(raw ?? '');
    if (index == null || !_package.partNames.contains('xl/sharedStrings.xml')) {
      return raw;
    }
    final document = _package.readXml('xl/sharedStrings.xml');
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
      final xfIndex = xfs.children.whereType<XmlElement>().length;
      final xf = XmlElement(XmlName('xf'), [
        XmlAttribute(
          XmlName('numFmtId'),
          '${_numberFormatId(style.numberFormat)}',
        ),
        XmlAttribute(XmlName('fontId'), '$fontId'),
        XmlAttribute(XmlName('fillId'), '$fillId'),
        XmlAttribute(XmlName('borderId'), '0'),
        XmlAttribute(XmlName('applyFont'), '1'),
        XmlAttribute(XmlName('applyFill'), '1'),
      ]);
      if (style.horizontalAlignment != null ||
          style.verticalAlignment != null) {
        final alignment = XmlElement(XmlName('alignment'));
        _setAttribute(alignment, 'horizontal', style.horizontalAlignment);
        _setAttribute(alignment, 'vertical', style.verticalAlignment);
        xf.children.add(alignment);
      }
      xfs.children.add(xf);
      _setAttribute(fonts, 'count', '${fontId + 1}');
      _setAttribute(fills, 'count', '${fillId + 1}');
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
    });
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
    });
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
    final workbook = _package.readXml(workbookPart);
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
    final document = _package.readXml(relPart);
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

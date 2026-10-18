part of 'spreadsheet_document.dart';

extension _SpreadsheetStructure on SpreadsheetDocument {
  void insertRows(int at, {int count = 1}) => _shiftRows(at, count);
  void deleteRows(int at, {int count = 1}) => _shiftRows(at, -count);
  void insertColumns(String column, {int count = 1}) =>
      _shiftColumns(_columnNumber(column), count);
  void deleteColumns(String column, {int count = 1}) =>
      _shiftColumns(_columnNumber(column), -count);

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
}

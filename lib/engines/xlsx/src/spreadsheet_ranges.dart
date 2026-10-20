part of 'spreadsheet_document.dart';

extension _SpreadsheetRanges on SpreadsheetDocument {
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
    bool enabled(SpreadsheetCellStyle style) => switch (property) {
      'Bold' => style.bold,
      'Italic' => style.italic,
      'Underline' => style.underline,
      'Strike' => style.strikeThrough,
      'Wrap' => style.wrapText,
      _ => false,
    };
    final target = !stylesInRange(range).every(enabled);
    _transformRangeStyle(
      range,
      (current) =>
          enabled(current) == target ? current : current.toggle(property),
    );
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
}

part of 'docx_document.dart';

const wordTableActions = [
  'addRowBefore',
  'addRowAfter',
  'deleteRow',
  'addColumnBefore',
  'addColumnAfter',
  'deleteColumn',
  'mergeRight',
  'splitCell',
  'deleteTable',
];

extension DocxTables on DocxDocument {
  bool get isInTable =>
      paragraphs.isNotEmpty &&
      paragraphs[selectedParagraphIndex.clamp(0, paragraphs.length - 1)]
          .ancestors
          .whereType<XmlElement>()
          .any((e) => DocxDocument.isWordElement(e, 'tc'));

  void insertTable(int rows, int columns) {
    if (rows < 1 || rows > 20 || columns < 1 || columns > 10) {
      throw const FormatException('Invalid table dimensions.');
    }
    if (paragraphs.isEmpty) appendPlainText('');
    package.patchXml('word/document.xml', (document) {
      final p = _paragraphAt(document, selectedParagraphIndex);
      final ns = p.namespaceUri!;
      final width = (9000 / columns).round();
      final table = XmlDocument.parse(
        '''<w:tbl xmlns:w="$ns"><w:tblPr>
<w:tblW w:w="9000" w:type="dxa"/><w:tblBorders>${['top', 'left', 'bottom', 'right', 'insideH', 'insideV'].map((side) => '<w:$side w:val="single" w:sz="4" w:color="808080"/>').join()}</w:tblBorders></w:tblPr>
<w:tblGrid>${List.filled(columns, '<w:gridCol w:w="$width"/>').join()}</w:tblGrid>
${List.filled(rows, '<w:tr>${List.filled(columns, '<w:tc><w:tcPr><w:tcW w:w="$width" w:type="dxa"/></w:tcPr><w:p/></w:tc>').join()}</w:tr>').join()}</w:tbl>''',
      ).rootElement.copy();
      final parent = p.parent!;
      parent.children.insert(parent.children.indexOf(p) + 1, table);
      if (parent is XmlElement &&
          DocxDocument.isWordElement(parent, 'tc') &&
          parent.childElements.last == table) {
        parent.children.add(XmlElement(XmlName('p', p.name.prefix)));
      }
      selectedParagraphIndex = document.descendants
          .whereType<XmlElement>()
          .where(DocxDocument.isWordParagraph)
          .toList()
          .indexOf(
            table.descendants.whereType<XmlElement>().firstWhere(
              DocxDocument.isWordParagraph,
            ),
          );
    });
    selectText(selectedParagraphIndex, 0, 0);
    selectedImageId = null;
  }

  void tableAction(String action) {
    if (!wordTableActions.contains(action) || !isInTable) {
      throw StateError('Select a table cell first.');
    }
    package.patchXml('word/document.xml', (document) {
      final p = _paragraphAt(document, selectedParagraphIndex);
      final cell = p.ancestors.whereType<XmlElement>().firstWhere(
        (e) => DocxDocument.isWordElement(e, 'tc'),
      );
      final row = cell.parentElement!;
      final table = row.parentElement!;
      final rows = _tableChildren(table, 'tr');
      final cells = _tableChildren(row, 'tc');
      final grid = _child(table, 'tblGrid');
      if (action == 'deleteTable') {
        _removeTable(table, p.name.prefix);
        return;
      }
      final columns = cells.fold<int>(0, (sum, c) => sum + _cellSpan(c));
      // Refuse operations that would silently corrupt imported irregular or
      // vertically merged grids. Their XML remains intact and readable.
      if (table.descendants.whereType<XmlElement>().any(
            (e) =>
                DocxDocument.isWordElement(e, 'vMerge') ||
                DocxDocument.isWordElement(e, 'gridBefore') ||
                DocxDocument.isWordElement(e, 'gridAfter'),
          ) ||
          rows.any(
            (r) =>
                _tableChildren(
                  r,
                  'tc',
                ).fold<int>(0, (n, c) => n + _cellSpan(c)) !=
                columns,
          )) {
        throw StateError('complexTable');
      }
      final cellIndex = cells.indexOf(cell);
      final column = cells
          .take(cellIndex)
          .fold<int>(0, (sum, c) => sum + _cellSpan(c));
      switch (action) {
        case 'addRowBefore':
        case 'addRowAfter':
          final added = copyWithNamespaces(row);
          _child(added, 'trPr')?.children.removeWhere(
            (e) =>
                e is XmlElement && DocxDocument.isWordElement(e, 'tblHeader'),
          );
          for (final c in _tableChildren(added, 'tc')) {
            c.children.removeWhere(
              (e) => e is! XmlElement || !DocxDocument.isWordElement(e, 'tcPr'),
            );
            c.children.add(XmlElement(XmlName('p', cell.name.prefix)));
          }
          table.children.insert(
            table.children.indexOf(row) + (action == 'addRowAfter' ? 1 : 0),
            added,
          );
        case 'deleteRow':
          if (rows.length == 1) {
            _removeTable(table, p.name.prefix);
          } else {
            row.parent!.children.remove(row);
          }
        case 'addColumnBefore':
        case 'addColumnAfter':
          final boundary =
              column + (action == 'addColumnAfter' ? _cellSpan(cell) : 0);
          for (final r in rows) {
            var offset = 0;
            var inserted = false;
            for (final c in _tableChildren(r, 'tc')) {
              final span = _cellSpan(c);
              if (boundary > offset && boundary < offset + span) {
                _setCellSpan(c, span + 1);
                inserted = true;
                break;
              }
              if (offset == boundary) {
                r.children.insert(r.children.indexOf(c), _emptyCell(c));
                inserted = true;
                break;
              }
              offset += span;
            }
            if (!inserted) {
              r.children.add(_emptyCell(_tableChildren(r, 'tc').last));
            }
          }
          final gridCols = grid == null
              ? <XmlElement>[]
              : _tableChildren(grid, 'gridCol');
          if (grid != null && gridCols.length == columns) {
            grid.children.insert(
              boundary == columns
                  ? grid.children.length
                  : grid.children.indexOf(gridCols[boundary]),
              gridCols[column].copy(),
            );
          }
        case 'deleteColumn':
          if (columns == 1) {
            _removeTable(table, p.name.prefix);
            break;
          }
          for (final r in rows) {
            var offset = 0;
            for (final c in _tableChildren(r, 'tc')) {
              final span = _cellSpan(c);
              if (column >= offset && column < offset + span) {
                if (span > 1) {
                  _setCellSpan(c, span - 1);
                } else {
                  r.children.remove(c);
                }
                break;
              }
              offset += span;
            }
          }
          if (grid != null &&
              _tableChildren(grid, 'gridCol').length == columns) {
            grid.children.remove(_tableChildren(grid, 'gridCol')[column]);
          }
        case 'mergeRight':
          if (cellIndex + 1 >= cells.length) {
            throw StateError('Select a cell with a right neighbour.');
          }
          final next = cells[cellIndex + 1];
          _setCellSpan(cell, _cellSpan(cell) + _cellSpan(next));
          cell.children.addAll(
            next.children
                .where(
                  (e) =>
                      e is! XmlElement ||
                      !DocxDocument.isWordElement(e, 'tcPr'),
                )
                .map((e) => e is XmlElement ? copyWithNamespaces(e) : e.copy()),
          );
          row.children.remove(next);
        case 'splitCell':
          final span = _cellSpan(cell);
          if (span == 1) throw StateError('Select a merged cell first.');
          _setCellSpan(cell, 1);
          final index = row.children.indexOf(cell);
          for (var i = 1; i < span; i++) {
            row.children.insert(index + i, _emptyCell(cell));
          }
      }
    });
    if (paragraphs.isEmpty) appendPlainText('');
    selectText(selectedParagraphIndex.clamp(0, paragraphs.length - 1), 0, 0);
    selectedImageId = null;
  }
}

List<XmlElement> _tableChildren(XmlElement element, String local) => element
    .childElements
    .where((e) => DocxDocument.isWordElement(e, local))
    .toList();
int _cellSpan(XmlElement cell) =>
    int.tryParse(_val(_child(_child(cell, 'tcPr'), 'gridSpan')) ?? '') ?? 1;
void _setCellSpan(XmlElement cell, int span) {
  _setProperty(cell, 'tcPr', 'gridSpan', span == 1 ? null : {'val': '$span'});
  _setProperty(cell, 'tcPr', 'tcW', {'w': '0', 'type': 'auto'});
  final properties = _child(cell, 'tcPr')!;
  final width = _child(properties, 'tcW')!;
  properties.children.remove(width);
  final conditional = _child(properties, 'cnfStyle');
  properties.children.insert(
    conditional == null ? 0 : properties.children.indexOf(conditional) + 1,
    width,
  );
  final gridSpan = _child(properties, 'gridSpan');
  if (gridSpan != null) {
    properties.children.remove(gridSpan);
    properties.children.insert(
      properties.children.indexOf(width) + 1,
      gridSpan,
    );
  }
}

XmlElement _emptyCell(XmlElement template) {
  final cell = copyWithNamespaces(template);
  cell.children.removeWhere(
    (e) => e is! XmlElement || !DocxDocument.isWordElement(e, 'tcPr'),
  );
  _setCellSpan(cell, 1);
  cell.children.add(XmlElement(XmlName('p', cell.name.prefix)));
  return cell;
}

void _removeTable(XmlElement table, String? prefix) {
  final parent = table.parent!;
  final paragraph = XmlElement(XmlName('p', prefix));
  paragraph.setAttribute(
    prefix == null ? 'xmlns' : 'xmlns:$prefix',
    table.namespaceUri!,
  );
  parent.children[parent.children.indexOf(table)] = paragraph;
}

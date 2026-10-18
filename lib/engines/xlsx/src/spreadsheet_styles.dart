part of 'spreadsheet_document.dart';

extension _SpreadsheetStyles on SpreadsheetDocument {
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
}

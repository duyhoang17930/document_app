part of 'spreadsheet_document.dart';

extension _SpreadsheetStyles on SpreadsheetDocument {
  static const _themeNames = [
    'lt1',
    'dk1',
    'lt2',
    'dk2',
    'accent1',
    'accent2',
    'accent3',
    'accent4',
    'accent5',
    'accent6',
    'hlink',
    'folHlink',
  ];

  static const _indexedColors = [
    '000000',
    'FFFFFF',
    'FF0000',
    '00FF00',
    '0000FF',
    'FFFF00',
    'FF00FF',
    '00FFFF',
    '000000',
    'FFFFFF',
    'FF0000',
    '00FF00',
    '0000FF',
    'FFFF00',
    'FF00FF',
    '00FFFF',
    '800000',
    '008000',
    '000080',
    '808000',
    '800080',
    '008080',
    'C0C0C0',
    '808080',
    '9999FF',
    '993366',
    'FFFFCC',
    'CCFFFF',
    '660066',
    'FF8080',
    '0066CC',
    'CCCCFF',
    '000080',
    'FF00FF',
    'FFFF00',
    '00FFFF',
    '800080',
    '800000',
    '008080',
    '0000FF',
    '00CCFF',
    'CCFFFF',
    'CCFFCC',
    'FFFF99',
    '99CCFF',
    'FF99CC',
    'CC99FF',
    'FFCC99',
    '3366FF',
    '33CCCC',
    '99CC00',
    'FFCC00',
    'FF9900',
    'FF6600',
    '666699',
    '969696',
    '003366',
    '339966',
    '003300',
    '333300',
    '993300',
    '993366',
    '333399',
    '333333',
  ];

  Map<int, String> get _themeColors => _themeColorCache ??= () {
    final themePart = _package.partNames
        .where((part) => part.startsWith('xl/theme/') && part.endsWith('.xml'))
        .firstOrNull;
    if (themePart == null) return const <int, String>{};
    final scheme = _descendant(_readXml(themePart).rootElement, 'clrScheme');
    if (scheme == null) return const <int, String>{};
    final result = <int, String>{};
    for (var index = 0; index < _themeNames.length; index++) {
      final entry = scheme.childElements
          .where((element) => element.name.local == _themeNames[index])
          .firstOrNull;
      final color = entry?.childElements.firstOrNull;
      final value = color == null
          ? null
          : _attribute(color, 'lastClr') ?? _attribute(color, 'val');
      if (value != null) result[index] = value;
    }
    return result;
  }();

  String? _styleColor(XmlElement? element) {
    if (element == null) return null;
    final localName = element.name.local;
    final valueName = _attribute(element, 'val');
    final rgb =
        _attribute(element, 'rgb') ??
        (localName == 'srgbClr' ? valueName : null) ??
        (localName == 'sysClr'
            ? _attribute(element, 'lastClr') ?? valueName
            : null);
    final indexed = int.tryParse(_attribute(element, 'indexed') ?? '');
    final theme =
        int.tryParse(_attribute(element, 'theme') ?? '') ??
        (localName == 'schemeClr' ? _themeNames.indexOf(valueName ?? '') : -1);
    final value =
        rgb ??
        (indexed != null && indexed >= 0 && indexed < _indexedColors.length
            ? _indexedColors[indexed]
            : theme < 0
            ? null
            : _themeColors[theme]);
    if (value == null || value.isEmpty) return null;
    final normalized = value.replaceFirst('#', '').toUpperCase();
    // Excel stores cell colors as ARGB, but its alpha byte is ignored in
    // cell formatting. Treat it as opaque so alpha=00 black doesn't vanish.
    final hex = normalized.length == 6
        ? 'FF$normalized'
        : normalized.length == 8
        ? 'FF${normalized.substring(2)}'
        : normalized;
    final color = int.tryParse(hex, radix: 16);
    if (color == null) return null;
    var tint = double.tryParse(_attribute(element, 'tint') ?? '') ?? 0;
    final lumMod =
        double.tryParse(_child(element, 'lumMod')?.getAttribute('val') ?? '') ??
        100000.0;
    final lumOff =
        double.tryParse(_child(element, 'lumOff')?.getAttribute('val') ?? '') ??
        0.0;
    if (lumMod != 100000 || lumOff != 0) {
      final base = int.tryParse(hex.substring(2), radix: 16);
      if (base != null) {
        final adjusted = [(base >> 16) & 0xff, (base >> 8) & 0xff, base & 0xff]
            .map(
              (channel) => (channel * lumMod / 100000 + 255 * lumOff / 100000)
                  .round()
                  .clamp(0, 255),
            );
        return 'FF${adjusted.map((channel) => channel.toRadixString(16).padLeft(2, '0')).join().toUpperCase()}';
      }
    }
    if (tint == 0) return hex;
    final channels = [(color >> 16) & 0xff, (color >> 8) & 0xff, color & 0xff]
        .map((channel) {
          final adjusted = tint < 0
              ? channel * (1 + tint)
              : channel * (1 - tint) + 255 * tint;
          return adjusted.round().clamp(0, 255);
        });
    return 'FF${channels.map((channel) => channel.toRadixString(16).padLeft(2, '0')).join().toUpperCase()}';
  }

  String? _themeFont(bool major) {
    final themePart = _package.partNames
        .where((part) => part.startsWith('xl/theme/') && part.endsWith('.xml'))
        .firstOrNull;
    if (themePart == null) return null;
    final scheme = _descendant(_readXml(themePart).rootElement, 'fontScheme');
    final fontSet = _child(scheme, major ? 'majorFont' : 'minorFont');
    final latin = _child(fontSet, 'latin');
    final typeface = _attribute(latin, 'typeface');
    return typeface == null || typeface.isEmpty ? null : typeface;
  }

  SpreadsheetCellStyle mergedStyleFor(String range) {
    final bounds = _SpreadsheetRanges(this)._rangeBounds(range);
    final anchor = styleFor(
      '${_columnName(bounds.first.column)}${bounds.first.row}',
    );
    SpreadsheetCellStyle? edgeStyle(
      Iterable<SpreadsheetCellStyle> candidates,
      String? Function(SpreadsheetCellStyle) getStyle,
    ) => candidates.where((style) => getStyle(style) != null).firstOrNull;
    final top = edgeStyle([
      for (
        var column = bounds.first.column;
        column <= bounds.last.column;
        column++
      )
        styleFor('${_columnName(column)}${bounds.first.row}'),
    ], (style) => style.topBorderStyle);
    final right = edgeStyle([
      for (var row = bounds.first.row; row <= bounds.last.row; row++)
        styleFor('${_columnName(bounds.last.column)}$row'),
    ], (style) => style.rightBorderStyle);
    final bottom = edgeStyle([
      for (
        var column = bounds.first.column;
        column <= bounds.last.column;
        column++
      )
        styleFor('${_columnName(column)}${bounds.last.row}'),
    ], (style) => style.bottomBorderStyle);
    final left = edgeStyle([
      for (var row = bounds.first.row; row <= bounds.last.row; row++)
        styleFor('${_columnName(bounds.first.column)}$row'),
    ], (style) => style.leftBorderStyle);
    return anchor.withBorders(
      topColor: top?.topBorderColor,
      topStyle: top?.topBorderStyle,
      rightColor: right?.rightBorderColor,
      rightStyle: right?.rightBorderStyle,
      bottomColor: bottom?.bottomBorderColor,
      bottomStyle: bottom?.bottomBorderStyle,
      leftColor: left?.leftBorderColor,
      leftStyle: left?.leftBorderStyle,
    );
  }

  SpreadsheetCellStyle styleFor(String address) {
    final cell = readCell(address);
    const defaultStyle = SpreadsheetCellStyle();
    if (!_package.partNames.contains('xl/styles.xml')) {
      return _applyConditionalFormatting(address, defaultStyle);
    }
    final styles = _readXml('xl/styles.xml');
    final root = styles.rootElement;
    if (cell.styleIndex == 0) {
      return _applyConditionalFormatting(address, defaultStyle);
    }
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
    final fontColor = _styleColor(_descendant(font, 'color'));
    final fontName = _attribute(_child(font, 'name'), 'val');
    final fillPattern = _child(fill, 'patternFill');
    final patternType = _attribute(fillPattern, 'patternType');
    final fillColor =
        patternType == null || patternType == 'none' || patternType == 'gray125'
        ? null
        : _styleColor(
            _child(fillPattern, 'fgColor') ?? _child(fillPattern, 'bgColor'),
          );
    final alignment = _child(xf, 'alignment');
    XmlElement? borderSide(String side) => _child(border, side);
    String? sideStyle(String side) => _attribute(borderSide(side), 'style');
    String? sideColor(String side) =>
        _styleColor(_descendant(borderSide(side), 'color'));
    final firstBorderSide = const [
      'left',
      'right',
      'top',
      'bottom',
    ].where((side) => sideStyle(side) != null).firstOrNull;
    final numFmtId = int.tryParse(_attribute(xf, 'numFmtId') ?? '') ?? 0;
    final formatCode = _child(root, 'numFmts')?.childElements
        .where((element) => element.name.local == 'numFmt')
        .where((element) => _attribute(element, 'numFmtId') == '$numFmtId')
        .map((element) => _attribute(element, 'formatCode'))
        .firstOrNull;
    final effectiveFormatCode =
        formatCode ??
        switch (numFmtId) {
          1 => '0',
          2 => '0.00',
          3 => '#,##0',
          4 => '#,##0.00',
          5 => r'\$#,##0',
          6 => r'\$#,##0;[Red](\$#,##0)',
          7 => r'\$#,##0.00',
          8 => r'\$#,##0.00;[Red](\$#,##0.00)',
          9 => '0%',
          10 => '0.00%',
          14 => 'm/d/yy',
          15 => 'd-mmm-yy',
          16 => 'd-mmm',
          17 => 'mmm-yy',
          18 => 'h:mm AM/PM',
          19 => 'h:mm:ss AM/PM',
          20 => 'h:mm',
          21 => 'h:mm:ss',
          22 => 'm/d/yy h:mm',
          _ => null,
        };
    final normalizedFormat = effectiveFormatCode
        ?.replaceAll(RegExp(r'\[[^\]]+\]'), '')
        .toLowerCase();
    final baseStyle = SpreadsheetCellStyle(
      bold: _child(font, 'b') != null,
      italic: _child(font, 'i') != null,
      underline: _child(font, 'u') != null,
      strikeThrough: _child(font, 'strike') != null,
      fontSize: double.tryParse(_attribute(_child(font, 'sz'), 'val') ?? ''),
      fontColor: fontColor,
      fontFamily: fontName?.startsWith('+mn-') == true
          ? _themeFont(false)
          : fontName?.startsWith('+mj-') == true
          ? _themeFont(true)
          : fontName,
      fillColor: fillColor,
      borderColor: firstBorderSide == null ? null : sideColor(firstBorderSide),
      borderStyle: firstBorderSide == null ? null : sideStyle(firstBorderSide),
      topBorderColor: sideColor('top'),
      topBorderStyle: sideStyle('top'),
      rightBorderColor: sideColor('right'),
      rightBorderStyle: sideStyle('right'),
      bottomBorderColor: sideColor('bottom'),
      bottomBorderStyle: sideStyle('bottom'),
      leftBorderColor: sideColor('left'),
      leftBorderStyle: sideStyle('left'),
      horizontalAlignment: _attribute(alignment, 'horizontal'),
      verticalAlignment: _attribute(alignment, 'vertical'),
      wrapText: _attribute(alignment, 'wrapText') == '1',
      numberFormat: numFmtId == 10 || (normalizedFormat?.contains('%') ?? false)
          ? 'percent'
          : numFmtId == 14 ||
                numFmtId == 15 ||
                numFmtId == 16 ||
                numFmtId == 17 ||
                numFmtId == 18 ||
                numFmtId == 19 ||
                numFmtId == 20 ||
                numFmtId == 21 ||
                numFmtId == 22 ||
                (normalizedFormat?.contains('y') ?? false) ||
                (normalizedFormat?.contains('d') ?? false)
          ? 'date'
          : (numFmtId >= 5 && numFmtId <= 8) ||
                (numFmtId >= 37 && numFmtId <= 44) ||
                numFmtId == 164 ||
                (normalizedFormat?.contains(r'$') ?? false) ||
                (normalizedFormat?.contains('€') ?? false) ||
                (normalizedFormat?.contains('£') ?? false) ||
                (normalizedFormat?.contains('¥') ?? false)
          ? 'currency'
          : numFmtId == 1 ||
                numFmtId == 2 ||
                numFmtId == 3 ||
                numFmtId == 4 ||
                (normalizedFormat?.contains('#') ?? false) ||
                (normalizedFormat?.contains('0') ?? false)
          ? 'number'
          : 'general',
      numberFormatCode: effectiveFormatCode,
    );
    return _applyConditionalFormatting(address, baseStyle);
  }

  SpreadsheetCellStyle _applyConditionalFormatting(
    String address,
    SpreadsheetCellStyle baseStyle,
  ) {
    if (!_package.partNames.contains('xl/styles.xml')) return baseStyle;
    final sheet = _readXml(_sheetPart).rootElement;
    final root = _readXml('xl/styles.xml').rootElement;
    final dxfs =
        _child(root, 'dxfs')?.childElements
            .where((element) => element.name.local == 'dxf')
            .toList() ??
        const <XmlElement>[];
    if (dxfs.isEmpty) return baseStyle;
    final target = _SpreadsheetRanges(this)._cellCoordinate(address);
    final currentValue = double.tryParse(readCell(address).value ?? '');
    var style = baseStyle;
    for (final conditional in sheet.childElements.where(
      (element) => element.name.local == 'conditionalFormatting',
    )) {
      final ranges = (_attribute(conditional, 'sqref') ?? '').split(
        RegExp(r'\s+'),
      );
      final matchingRange = ranges.where((range) {
        if (range.isEmpty) return false;
        final bounds = _SpreadsheetRanges(this)._rangeBounds(range);
        return target.column >= bounds.first.column &&
            target.column <= bounds.last.column &&
            target.row >= bounds.first.row &&
            target.row <= bounds.last.row;
      }).firstOrNull;
      if (matchingRange == null) continue;
      for (final rule in conditional.childElements.where(
        (element) => element.name.local == 'cfRule',
      )) {
        if (_attribute(rule, 'type') == 'iconSet' && currentValue != null) {
          final icon = _conditionalIcon(rule, matchingRange, currentValue);
          if (icon != null) {
            style = style.merge(
              SpreadsheetCellStyle(
                conditionalIcon: icon.$1,
                conditionalIconColor: icon.$2,
              ),
            );
          }
          continue;
        }
        if (!_conditionalRuleMatches(
          rule,
          matchingRange,
          target,
          currentValue,
        )) {
          continue;
        }
        final differentialId =
            int.tryParse(_attribute(rule, 'dxfId') ?? '') ?? -1;
        if (differentialId < 0 || differentialId >= dxfs.length) continue;
        style = style.merge(_differentialStyle(dxfs[differentialId]));
      }
    }
    return style;
  }

  (String, String)? _conditionalIcon(
    XmlElement rule,
    String range,
    double currentValue,
  ) {
    final iconSet = _child(rule, 'iconSet');
    final kind = _attribute(iconSet, 'iconSet') ?? '3TrafficLights1';
    final markers =
        iconSet?.childElements
            .where((element) => element.name.local == 'cfvo')
            .toList() ??
        const <XmlElement>[];
    if (markers.length < 3) return null;

    final bounds = _SpreadsheetRanges(this)._rangeBounds(range);
    final values = <double>[];
    final area =
        (bounds.last.column - bounds.first.column + 1) *
        (bounds.last.row - bounds.first.row + 1);
    if (area <= 5000) {
      for (var row = bounds.first.row; row <= bounds.last.row; row++) {
        for (
          var column = bounds.first.column;
          column <= bounds.last.column;
          column++
        ) {
          final value = double.tryParse(
            readCell('${_columnName(column)}$row').value ?? '',
          );
          if (value != null) values.add(value);
        }
      }
    }
    final minimum = values.isEmpty
        ? 0.0
        : values.reduce((a, b) => a < b ? a : b);
    final maximum = values.isEmpty
        ? currentValue
        : values.reduce((a, b) => a > b ? a : b);
    double threshold(XmlElement marker) {
      final value = double.tryParse(_attribute(marker, 'val') ?? '') ?? 0;
      return switch (_attribute(marker, 'type')) {
        'min' => minimum,
        'max' => maximum,
        'percent' => minimum + (maximum - minimum) * value / 100,
        _ => value,
      };
    }

    var index = currentValue < threshold(markers[1])
        ? 0
        : currentValue < threshold(markers[2])
        ? 1
        : 2;
    if (_attribute(iconSet, 'reverse') == '1') index = 2 - index;
    final family = kind.toLowerCase();
    final icons = family.contains('arrow')
        ? const ['↓', '→', '↑']
        : family.contains('traffic')
        ? const ['●', '●', '●']
        : family.contains('flag')
        ? const ['▼', '▶', '▲']
        : family.contains('star')
        ? const ['★', '★★', '★★★']
        : family.contains('3symbols')
        ? const ['×', '!', '✓']
        : const ['●', '●', '●'];
    final colors =
        family.contains('traffic') ||
            family.contains('3symbols') ||
            family.contains('flag') ||
            family.contains('arrow')
        ? const ['FFD13438', 'FFFFC000', 'FF70AD47']
        : const ['FF70AD47', 'FFFFC000', 'FFD13438'];
    return (icons[index], colors[index]);
  }

  bool _conditionalRuleMatches(
    XmlElement rule,
    String range,
    _CellCoordinate target,
    double? currentValue,
  ) {
    if (currentValue == null) return false;
    final formulas = rule.childElements
        .where((element) => element.name.local == 'formula')
        .map((element) => element.innerText.trim().replaceFirst('=', ''))
        .toList();
    final type = _attribute(rule, 'type');
    if (type == 'cellIs' && formulas.isNotEmpty) {
      final comparison = double.tryParse(formulas.first);
      if (comparison == null) return false;
      return switch (_attribute(rule, 'operator')) {
        'lessThan' => currentValue < comparison,
        'lessThanOrEqual' => currentValue <= comparison,
        'greaterThan' => currentValue > comparison,
        'greaterThanOrEqual' => currentValue >= comparison,
        'equal' => currentValue == comparison,
        'notEqual' => currentValue != comparison,
        'between' when formulas.length > 1 =>
          currentValue >= comparison &&
              currentValue <= (double.tryParse(formulas[1]) ?? comparison),
        'notBetween' when formulas.length > 1 =>
          currentValue < comparison ||
              currentValue > (double.tryParse(formulas[1]) ?? comparison),
        _ => false,
      };
    }
    if (type != 'expression' || formulas.isEmpty) return false;
    final origin = _SpreadsheetRanges(
      this,
    )._cellCoordinate(range.split(':').first);
    final formula = const SpreadsheetFormulaEngine().translateReferences(
      formulas.first,
      rowDelta: target.row - origin.row,
      columnDelta: target.column - origin.column,
    );
    final expression = RegExp(
      r'^\$?([A-Z]{1,3})\$?(\d+)\s*(<=|>=|<>|=|<|>)\s*(-?\d+(?:\.\d+)?)$',
      caseSensitive: false,
    ).firstMatch(formula);
    if (expression == null) return false;
    final referencedValue = double.tryParse(
      readCell('${expression[1]}${expression[2]}').value ?? '',
    );
    final expected = double.tryParse(expression[4]!);
    if (referencedValue == null || expected == null) return false;
    return switch (expression[3]) {
      '<' => referencedValue < expected,
      '<=' => referencedValue <= expected,
      '>' => referencedValue > expected,
      '>=' => referencedValue >= expected,
      '=' => referencedValue == expected,
      '<>' => referencedValue != expected,
      _ => false,
    };
  }

  SpreadsheetCellStyle _differentialStyle(XmlElement dxf) {
    final font = _child(dxf, 'font');
    final fill = _child(dxf, 'fill');
    final pattern = _child(fill, 'patternFill');
    final fillColor = _styleColor(
      _child(pattern, 'fgColor') ?? _child(pattern, 'bgColor'),
    );
    final border = _child(dxf, 'border');
    XmlElement? side(String name) => _child(border, name);
    String? sideStyle(String name) => _attribute(side(name), 'style');
    String? sideColor(String name) =>
        _styleColor(_descendant(side(name), 'color'));
    final firstSide = const [
      'left',
      'right',
      'top',
      'bottom',
    ].where((name) => sideStyle(name) != null).firstOrNull;
    return SpreadsheetCellStyle(
      bold: _child(font, 'b') != null,
      italic: _child(font, 'i') != null,
      underline: _child(font, 'u') != null,
      strikeThrough: _child(font, 'strike') != null,
      fontColor: _styleColor(_child(font, 'color')),
      fillColor: fillColor,
      borderColor: firstSide == null ? null : sideColor(firstSide),
      borderStyle: firstSide == null ? null : sideStyle(firstSide),
      topBorderColor: sideColor('top'),
      topBorderStyle: sideStyle('top'),
      rightBorderColor: sideColor('right'),
      rightBorderStyle: sideStyle('right'),
      bottomBorderColor: sideColor('bottom'),
      bottomBorderStyle: sideStyle('bottom'),
      leftBorderColor: sideColor('left'),
      leftBorderStyle: sideStyle('left'),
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
      if (style.fontFamily != null) {
        font.children.add(
          XmlElement(XmlName('name'), [
            XmlAttribute(XmlName('val'), style.fontFamily!),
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

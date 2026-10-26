part of 'spreadsheet_document.dart';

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
    document._expandedSharedFormulaParts.clear();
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
    this.fontFamily,
    this.fillColor,
    this.borderColor,
    this.borderStyle,
    this.topBorderColor,
    this.topBorderStyle,
    this.rightBorderColor,
    this.rightBorderStyle,
    this.bottomBorderColor,
    this.bottomBorderStyle,
    this.leftBorderColor,
    this.leftBorderStyle,
    this.horizontalAlignment,
    this.verticalAlignment,
    this.wrapText = false,
    this.numberFormat = 'general',
    this.numberFormatCode,
    this.conditionalIcon,
    this.conditionalIconColor,
  });

  final bool bold;
  final bool italic;
  final bool underline;
  final bool strikeThrough;
  final double? fontSize;
  final String? fontColor;
  final String? fontFamily;
  final String? fillColor;
  final String? borderColor;
  final String? borderStyle;
  final String? topBorderColor, topBorderStyle;
  final String? rightBorderColor, rightBorderStyle;
  final String? bottomBorderColor, bottomBorderStyle;
  final String? leftBorderColor, leftBorderStyle;
  final String? horizontalAlignment;
  final String? verticalAlignment;
  final bool wrapText;
  final String numberFormat;
  final String? numberFormatCode;
  final String? conditionalIcon, conditionalIconColor;

  SpreadsheetCellStyle toggle(String property) => SpreadsheetCellStyle(
    bold: property == 'Bold' ? !bold : bold,
    italic: property == 'Italic' ? !italic : italic,
    underline: property == 'Underline' ? !underline : underline,
    strikeThrough: property == 'Strike' ? !strikeThrough : strikeThrough,
    fontSize: fontSize,
    fontColor: fontColor,
    fontFamily: fontFamily,
    fillColor: fillColor,
    borderColor: borderColor,
    borderStyle: borderStyle,
    topBorderColor: topBorderColor,
    topBorderStyle: topBorderStyle,
    rightBorderColor: rightBorderColor,
    rightBorderStyle: rightBorderStyle,
    bottomBorderColor: bottomBorderColor,
    bottomBorderStyle: bottomBorderStyle,
    leftBorderColor: leftBorderColor,
    leftBorderStyle: leftBorderStyle,
    horizontalAlignment: horizontalAlignment,
    verticalAlignment: verticalAlignment,
    wrapText: property == 'Wrap' ? !wrapText : wrapText,
    numberFormat: numberFormat,
    numberFormatCode: numberFormatCode,
    conditionalIcon: conditionalIcon,
    conditionalIconColor: conditionalIconColor,
  );

  SpreadsheetCellStyle withBorders({
    String? topColor,
    String? topStyle,
    String? rightColor,
    String? rightStyle,
    String? bottomColor,
    String? bottomStyle,
    String? leftColor,
    String? leftStyle,
  }) => SpreadsheetCellStyle(
    bold: bold,
    italic: italic,
    underline: underline,
    strikeThrough: strikeThrough,
    fontSize: fontSize,
    fontColor: fontColor,
    fontFamily: fontFamily,
    fillColor: fillColor,
    topBorderColor: topColor,
    topBorderStyle: topStyle,
    rightBorderColor: rightColor,
    rightBorderStyle: rightStyle,
    bottomBorderColor: bottomColor,
    bottomBorderStyle: bottomStyle,
    leftBorderColor: leftColor,
    leftBorderStyle: leftStyle,
    horizontalAlignment: horizontalAlignment,
    verticalAlignment: verticalAlignment,
    wrapText: wrapText,
    numberFormat: numberFormat,
    numberFormatCode: numberFormatCode,
    conditionalIcon: conditionalIcon,
    conditionalIconColor: conditionalIconColor,
  );

  SpreadsheetCellStyle merge(SpreadsheetCellStyle update) {
    return SpreadsheetCellStyle(
      bold: bold || update.bold,
      italic: italic || update.italic,
      underline: underline || update.underline,
      strikeThrough: strikeThrough || update.strikeThrough,
      fontSize: update.fontSize ?? fontSize,
      fontColor: update.fontColor ?? fontColor,
      fontFamily: update.fontFamily ?? fontFamily,
      fillColor: update.fillColor ?? fillColor,
      borderColor: update.borderColor ?? borderColor,
      borderStyle: update.borderStyle ?? borderStyle,
      topBorderColor: update.topBorderColor ?? topBorderColor,
      topBorderStyle: update.topBorderStyle ?? topBorderStyle,
      rightBorderColor: update.rightBorderColor ?? rightBorderColor,
      rightBorderStyle: update.rightBorderStyle ?? rightBorderStyle,
      bottomBorderColor: update.bottomBorderColor ?? bottomBorderColor,
      bottomBorderStyle: update.bottomBorderStyle ?? bottomBorderStyle,
      leftBorderColor: update.leftBorderColor ?? leftBorderColor,
      leftBorderStyle: update.leftBorderStyle ?? leftBorderStyle,
      horizontalAlignment: update.horizontalAlignment ?? horizontalAlignment,
      verticalAlignment: update.verticalAlignment ?? verticalAlignment,
      wrapText: wrapText || update.wrapText,
      numberFormat: update.numberFormat == 'general'
          ? numberFormat
          : update.numberFormat,
      numberFormatCode:
          update.numberFormatCode ??
          (update.numberFormat != 'general' &&
                  update.numberFormat != numberFormat
              ? null
              : numberFormatCode),
      conditionalIcon: update.conditionalIcon ?? conditionalIcon,
      conditionalIconColor: update.conditionalIconColor ?? conditionalIconColor,
    );
  }
}

final class SpreadsheetSheet {
  const SpreadsheetSheet({required this.part, required this.name});

  final String part;
  final String name;
}

final class SpreadsheetChartSeries {
  const SpreadsheetChartSeries({
    required this.name,
    required this.values,
    required this.color,
    this.kind,
    this.grouping = 'standard',
    this.chartGroup = 0,
  });

  final String name;
  final List<double> values;
  final String? color;
  final String? kind;
  final String grouping;
  final int chartGroup;
}

final class SpreadsheetChart {
  const SpreadsheetChart({
    required this.kind,
    required this.title,
    required this.categories,
    required this.series,
    this.showLegend = false,
    this.legendPosition = 'b',
    this.valueFormatCode,
    this.categoryAxisTitle = '',
    this.valueAxisTitle = '',
    this.showMajorGridlines = true,
    this.fontFamily,
  });

  final String kind, title;
  final List<String> categories;
  final List<SpreadsheetChartSeries> series;
  final bool showLegend;
  final String legendPosition;
  final String? valueFormatCode;
  final String categoryAxisTitle, valueAxisTitle;
  final bool showMajorGridlines;
  final String? fontFamily;
}

final class SpreadsheetDrawingObject {
  const SpreadsheetDrawingObject({
    required this.fromColumn,
    required this.fromRow,
    required this.fromColumnOffset,
    required this.fromRowOffset,
    required this.toColumn,
    required this.toRow,
    required this.toColumnOffset,
    required this.toRowOffset,
    this.absoluteLeft,
    this.absoluteTop,
    this.absoluteWidth,
    this.absoluteHeight,
    this.image,
    this.chart,
    this.shapeText,
    this.shapeFill,
    this.shapeBorder,
  });

  final int fromColumn, fromRow, toColumn, toRow;
  final double fromColumnOffset, fromRowOffset;
  final double toColumnOffset, toRowOffset;
  final double? absoluteLeft, absoluteTop, absoluteWidth, absoluteHeight;
  final Uint8List? image;
  final SpreadsheetChart? chart;
  final String? shapeText, shapeFill, shapeBorder;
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

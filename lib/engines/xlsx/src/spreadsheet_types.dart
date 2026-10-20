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
    wrapText: property == 'Wrap' ? !wrapText : wrapText,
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

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:syncfusion_flutter_pdf/pdf.dart' as pdf;

enum WordPrintBorder { none, singleThin, singleThick, doubleThin, doubleThick }

enum WordPrintPaper {
  a3('A3', 297, 420),
  a4('A4', 210, 297),
  b5('B5', 176, 250),
  tabloid('Tabloid', 279.4, 431.8),
  jisB5('JIS B5', 182, 257),
  legal('US Legal', 215.9, 355.6),
  letter('US Letter', 215.9, 279.4);

  const WordPrintPaper(this.label, this.widthMm, this.heightMm);
  final String label;
  final double widthMm, heightMm;
}

/// Only the exported snapshot is transformed; the editable document is untouched.
class WordPrintSettings {
  int copies = 1, scale = 100, firstPage = 1, lastPage = 1, pagesPerSheet = 1;
  bool allPages = true, landscape = false, flip = false, booklet = false;
  WordPrintPaper paper = WordPrintPaper.a4;
  WordPrintBorder border = WordPrintBorder.none;
  final excluded = <int>{};

  Size get sheetSize {
    final size = Size(paper.widthMm * 72 / 25.4, paper.heightMm * 72 / 25.4);
    return landscape || booklet ? Size(size.height, size.width) : size;
  }

  List<int> pages(int count, {bool includeExcluded = false}) => [
    for (
      var p = allPages ? 1 : firstPage;
      p <= (allPages ? count : lastPage);
      p++
    )
      if (includeExcluded || !excluded.contains(p)) p - 1,
  ];

  List<List<int?>> sheets(int count, {bool includeExcluded = false}) {
    final selected = pages(count, includeExcluded: includeExcluded);
    if (booklet) {
      final padded = <int?>[...selected];
      while (padded.length % 4 != 0) {
        padded.add(null);
      }
      final result = <List<int?>>[];
      for (var i = 0; i < padded.length ~/ 2; i += 2) {
        result.add([padded[padded.length - 1 - i], padded[i]]);
        result.add([padded[i + 1], padded[padded.length - 2 - i]]);
      }
      return result;
    }
    return [
      for (var i = 0; i < selected.length; i += pagesPerSheet)
        selected.sublist(i, math.min(i + pagesPerSheet, selected.length)),
    ];
  }

  (int, int) get grid {
    final n = booklet ? 2 : pagesPerSheet;
    final columns = switch (n) {
      1 => 1,
      2 || 4 => 2,
      6 || 9 => 3,
      _ => 4,
    };
    return (columns, (n / columns).ceil());
  }
}

Future<Uint8List> buildWordPrintPdf(
  Uint8List bytes,
  WordPrintSettings settings,
) async {
  final source = pdf.PdfDocument(inputBytes: bytes);
  final output = pdf.PdfDocument();
  try {
    final sheets = settings.sheets(source.pages.count);
    if (sheets.isEmpty) throw const FormatException('No selected pages');
    final size = settings.sheetSize;
    output.pageSettings.orientation = size.width > size.height
        ? pdf.PdfPageOrientation.landscape
        : pdf.PdfPageOrientation.portrait;
    output.pageSettings.size = size;
    output.pageSettings.margins.all = 0;
    final (columns, rows) = settings.grid;
    final cell = Size(size.width / columns, size.height / rows);
    for (var copy = 0; copy < settings.copies; copy++) {
      for (final sheet in sheets) {
        final graphics = output.pages.add().graphics;
        for (var slot = 0; slot < sheet.length; slot++) {
          final index = sheet[slot];
          if (index == null) continue;
          final template = source.pages[index].createTemplate();
          final rotate =
              settings.landscape &&
              !settings.booklet &&
              settings.pagesPerSheet == 1 &&
              template.size.height > template.size.width;
          final original = rotate
              ? Size(template.size.height, template.size.width)
              : template.size;
          final factor =
              math.min(
                cell.width / original.width,
                cell.height / original.height,
              ) *
              settings.scale /
              100;
          final center = Offset(
            (slot % columns + .5) * cell.width,
            (slot ~/ columns + .5) * cell.height,
          );
          final state = graphics.save();
          graphics.setClip(
            bounds: Rect.fromLTWH(
              slot % columns * cell.width,
              slot ~/ columns * cell.height,
              cell.width,
              cell.height,
            ),
          );
          graphics.translateTransform(center.dx, center.dy);
          if (rotate) graphics.rotateTransform(-90);
          final drawn = Size(
            template.size.width * factor,
            template.size.height * factor,
          );
          // A signed template size mirrors its vector content. After rotation,
          // mirror the local Y axis to keep the sheet's horizontal flip.
          final flipX = settings.flip && !rotate;
          final flipY = settings.flip && rotate;
          graphics.drawPdfTemplate(
            template,
            Offset(
              (flipX ? 1 : -1) * drawn.width / 2,
              (flipY ? 1 : -1) * drawn.height / 2,
            ),
            Size(
              (flipX ? -1 : 1) * drawn.width,
              (flipY ? -1 : 1) * drawn.height,
            ),
          );
          graphics.restore(state);
          if (settings.border != WordPrintBorder.none) {
            final thick =
                settings.border == WordPrintBorder.singleThick ||
                settings.border == WordPrintBorder.doubleThick;
            final pen = pdf.PdfPen(
              pdf.PdfColor(0, 0, 0),
              width: thick ? 1.5 : .5,
            );
            final rect = Rect.fromCenter(
              center: center,
              width: cell.width - 4,
              height: cell.height - 4,
            );
            graphics.drawRectangle(pen: pen, bounds: rect);
            if (settings.border == WordPrintBorder.doubleThin ||
                settings.border == WordPrintBorder.doubleThick) {
              graphics.drawRectangle(pen: pen, bounds: rect.deflate(3));
            }
          }
        }
      }
    }
    return Uint8List.fromList(await output.save());
  } finally {
    output.dispose();
    source.dispose();
  }
}

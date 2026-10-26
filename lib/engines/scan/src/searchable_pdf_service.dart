import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_document/pdf_document.dart' as parsed_pdf;

import 'ocr_service.dart';

final class SearchablePdfPage {
  const SearchablePdfPage({required this.image, required this.ocr});

  final Uint8List image;
  final OcrPageResult ocr;
}

final class SearchablePdfService {
  const SearchablePdfService();

  Future<Uint8List> build(
    List<SearchablePdfPage> pages, {
    Uint8List? fontBytes,
  }) async {
    if (pages.isEmpty) {
      throw const FormatException('No scanned pages to export.');
    }
    if (pages.any((page) => !page.ocr.hasTextGeometry)) {
      throw const FormatException(
        'Searchable PDF requires OCR bounding boxes for every page.',
      );
    }
    final font =
        fontBytes ??
        (await rootBundle.load(
          'assets/fonts/NotoSans-Regular.ttf',
        )).buffer.asUint8List();
    final images = [for (final page in pages) page.image];
    final ocr = [
      for (final page in pages)
        [
          for (final line in page.ocr.lines)
            <String, Object>{
              'text': line.text,
              'left': line.left,
              'top': line.top,
              'width': line.width,
              'height': line.height,
            },
        ],
    ];
    final dimensions = [
      for (final page in pages)
        <int>[page.ocr.imageWidth, page.ocr.imageHeight],
    ];
    final output = await Isolate.run(
      () => _buildInIsolate(images, ocr, dimensions, font),
    );
    final parsed = parsed_pdf.PdfDocument.open(output);
    if (parsed.pageCount != pages.length) {
      throw const FormatException('Searchable PDF validation failed.');
    }
    return output;
  }
}

Future<Uint8List> _buildInIsolate(
  List<Uint8List> images,
  List<List<Map<String, Object>>> ocr,
  List<List<int>> dimensions,
  Uint8List fontBytes,
) async {
  final document = pw.Document();
  final font = pw.Font.ttf(ByteData.sublistView(fontBytes));
  for (var index = 0; index < images.length; index++) {
    final image = pw.MemoryImage(images[index]);
    final pageWidth = 595.0;
    final lines = ocr[index];
    final words = [for (final line in lines) ..._splitLineIntoWordBoxes(line)];
    final sourceWidth = dimensions[index][0].toDouble().clamp(1, 100000);
    final sourceHeight = dimensions[index][1].toDouble().clamp(1, 100000);
    final scale = pageWidth / sourceWidth;
    final height = sourceHeight * scale;
    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(pageWidth, height, marginAll: 0),
        build: (context) => pw.Stack(
          children: [
            pw.Positioned.fill(child: pw.Image(image, fit: pw.BoxFit.fill)),
            for (final line in words)
              if ((line['text'] as String).isNotEmpty)
                pw.Positioned(
                  left: (line['left'] as double) * scale,
                  top: (line['top'] as double) * scale,
                  right:
                      pageWidth -
                      ((line['left'] as double) + (line['width'] as double)) *
                          scale,
                  bottom:
                      height -
                      ((line['top'] as double) + (line['height'] as double)) *
                          scale,
                  child: pw.Opacity(
                    opacity: 0,
                    child: pw.FittedBox(
                      fit: pw.BoxFit.fill,
                      child: pw.Text(
                        line['text'] as String,
                        maxLines: 1,
                        style: pw.TextStyle(
                          font: font,
                          // Layout the complete line before fitting it into
                          // the OCR box. A large pre-fit font can wrap/clip
                          // trailing words before FittedBox gets to scale it.
                          fontSize: 1,
                          color: PdfColors.black,
                        ),
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
  return document.save();
}

List<Map<String, Object>> _splitLineIntoWordBoxes(Map<String, Object> line) {
  final text = (line['text'] as String).trim();
  final words = text.split(RegExp(r'\s+'));
  if (words.length <= 1) return [line];
  final totalUnits = words.fold<int>(
    words.length - 1,
    (total, word) => total + word.runes.length,
  );
  final lineLeft = line['left'] as double;
  final lineWidth = line['width'] as double;
  var consumedUnits = 0;
  final result = <Map<String, Object>>[];
  for (final word in words) {
    result.add({
      'text': word,
      'left': lineLeft + lineWidth * consumedUnits / totalUnits,
      'top': line['top']!,
      'width': lineWidth * word.runes.length / totalUnits,
      'height': line['height']!,
    });
    consumedUnits += word.runes.length + 1;
  }
  return result;
}

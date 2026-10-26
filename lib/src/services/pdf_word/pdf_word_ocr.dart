import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:xml/xml.dart';
import 'package:document_app/engines/scan/engine_scan.dart';
import 'pdf_word_model.dart';

class PdfWordOcrResult {
  const PdfWordOcrResult(this.glyphs, {this.lowConfidence = false});
  final List<WordGlyph> glyphs;
  final bool lowConfidence;
}

abstract interface class PdfWordOcr {
  bool get supported;
  Future<PdfWordOcrResult> recognize(
    Uint8List png,
    int width,
    int height,
    double pageWidth,
    double pageHeight,
    PdfWordCancellation cancel,
  );
}

/// Bundled eng+vie models. Waits for native recognition to settle before deleting
/// its input, including cancellation; no timeout that abandons a native job.
class NativePdfWordOcr implements PdfWordOcr {
  const NativePdfWordOcr();
  @override
  bool get supported => Platform.isAndroid; // hOCR boxes are not available on iOS.
  @override
  Future<PdfWordOcrResult> recognize(
    Uint8List png,
    int width,
    int height,
    double pageWidth,
    double pageHeight,
    PdfWordCancellation cancel,
  ) async {
    if (!supported) throw const PdfWordFailure('offline-ocr-unavailable');
    cancel.check();
    final dir = await (await getTemporaryDirectory()).createTemp(
      'pdf-word-ocr-',
    );
    final file = File('${dir.path}/page.png');
    try {
      await file.writeAsBytes(png, flush: true);
      cancel.check();
      final hocr = await const TesseractOcrBackend().recognize(
        file.path,
        'vie+eng',
        hocr: true,
        isCancelled: () => cancel.isCancelled,
      );
      cancel.check();
      return parsePdfWordHocr(hocr, width, height, pageWidth, pageHeight);
    } finally {
      await dir.delete(recursive: true);
    }
  }
}

PdfWordOcrResult parsePdfWordHocr(
  String hocr,
  int width,
  int height,
  double pageWidth,
  double pageHeight,
) {
  try {
    final xml = XmlDocument.parse(hocr);
    final glyphs = <WordGlyph>[];
    var low = false;
    for (final word in xml.descendants.whereType<XmlElement>()) {
      if (!(word.getAttribute('class') ?? '')
          .split(' ')
          .contains('ocrx_word')) {
        continue;
      }
      final title = word.getAttribute('title') ?? '';
      final box = RegExp(
        r'\bbbox\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)',
      ).firstMatch(title);
      final confidence = RegExp(r'\bx_wconf\s+(\d+)').firstMatch(title);
      final text = word.innerText.trim();
      if (box == null || text.isEmpty) continue;
      if (confidence == null || int.parse(confidence[1]!) < 70) low = true;
      final x = double.parse(box[1]!),
          y = double.parse(box[2]!),
          right = double.parse(box[3]!),
          bottom = double.parse(box[4]!);
      if (right <= x || bottom <= y || right > width || bottom > height) {
        continue;
      }
      glyphs.add(
        WordGlyph(
          text,
          WordBox(
            x / width * pageWidth,
            y / height * pageHeight,
            (right - x) / width * pageWidth,
            (bottom - y) / height * pageHeight,
          ),
          wordBoundary: true,
        ),
      );
    }
    return PdfWordOcrResult(glyphs, lowConfidence: low);
  } on FormatException {
    throw const PdfWordFailure('ocr-invalid-result');
  }
}

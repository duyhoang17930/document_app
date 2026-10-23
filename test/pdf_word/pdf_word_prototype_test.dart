import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:pdfrx/pdfrx.dart';
import 'package:image/image.dart' as img;
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/src/services/pdf_word/pdf_word_service.dart';
import 'package:document_app/src/services/pdf_word/pdf_word_ocr.dart';

class FixtureOcr implements PdfWordOcr {
  int calls = 0;
  @override
  bool get supported => true;
  @override
  Future<PdfWordOcrResult> recognize(
    Uint8List png,
    int width,
    int height,
    double pageWidth,
    double pageHeight,
    PdfWordCancellation cancel,
  ) async {
    calls++;
    expect(img.decodePng(png), isNotNull);
    return parsePdfWordHocr(
      '<html><body><span class="ocrx_word" title="bbox 50 50 300 100; x_wconf 91">Scan offline fixture</span></body></html>',
      width,
      height,
      pageWidth,
      pageHeight,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('prototype text and scan create real editable DOCX', () async {
    final dir = await Directory.systemTemp.createTemp('pdf-word-prototype-');
    addTearDown(() => dir.delete(recursive: true));
    Pdfrx.getCacheDirectory = () => dir.path;
    Pdfrx.pdfiumModulePath = File(
      'build/native_assets/linux/libpdfium.so',
    ).absolute.path;
    final font = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
    );
    final text = pw.Document();
    text.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) => pw.Text(
          'Tiếng Việt – Hello editable Word',
          style: pw.TextStyle(font: font),
        ),
      ),
    );
    final input = File('${dir.path}/text.pdf');
    await input.writeAsBytes(await text.save());
    final original = await input.readAsBytes();
    final ocr = FixtureOcr();
    final service = PdfWordService(ocr: ocr, initialize: () async {});
    late final PdfWordResult result;
    try {
      result = await service.convert(input.path);
    } on PdfWordFailure catch (e) {
      fail('${e.code}: ${e.cause}\n${e.originalStack}');
    }
    expect(
      DocxDocument(OoxmlPackage.open(result.bytes)).plainText,
      contains('Tiếng Việt'),
    );
    expect(ocr.calls, 0);
    expect(result.pages, [PdfWordPageKind.text]);
    expect(await input.readAsBytes(), original);
    final scan = pw.Document();
    final image = img.Image(width: 400, height: 300)
      ..clear(img.ColorRgb8(255, 255, 255));
    img.fillRect(
      image,
      x1: 40,
      y1: 40,
      x2: 300,
      y2: 70,
      color: img.ColorRgb8(0, 0, 0),
    );
    scan.addPage(
      pw.Page(build: (_) => pw.Image(pw.MemoryImage(img.encodePng(image)))),
    );
    final scanned = File('${dir.path}/scan.pdf');
    await scanned.writeAsBytes(await scan.save());
    final converted = await service.convert(scanned.path);
    expect(ocr.calls, 1);
    expect(converted.pages, [PdfWordPageKind.scan]);
    final package = OoxmlPackage.open(converted.bytes);
    expect(DocxDocument(package).plainText, contains('Scan offline fixture'));
    expect(
      package.partNames.where((n) => n.startsWith('word/media/')),
      isEmpty,
    );
  });
}

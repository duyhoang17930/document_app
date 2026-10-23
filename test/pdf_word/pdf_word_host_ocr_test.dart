import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:pdfrx/pdfrx.dart' show PdfDocument, Pdfrx;
import 'package:image/image.dart' as img;
import 'package:document_app/src/services/pdf_word/pdf_word_service.dart';
import 'package:document_app/src/services/pdf_word/pdf_word_ocr.dart';
import 'package:document_app/engines/docx/src/docx_document.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';

class HostFixtureOcr implements PdfWordOcr {
  HostFixtureOcr(this.root);
  final Directory root;
  @override
  bool get supported => true;
  @override
  Future<PdfWordOcrResult> recognize(
    Uint8List png,
    int width,
    int height,
    double pw,
    double ph,
    PdfWordCancellation cancel,
  ) async {
    final file = File('${root.path}/ocr-input.png');
    await file.writeAsBytes(png);
    cancel.check();
    final run = await Process.run('python3', [
      'tools/word_editor/tests/pdf-word-host-ocr.py',
      file.path,
      Directory('assets/tessdata').absolute.path,
    ]);
    cancel.check();
    if (run.exitCode != 0) {
      throw StateError('host OCR fixture failed: ${run.stderr}');
    }
    return parsePdfWordHocr(run.stdout.toString(), width, height, pw, ph);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'real host Tesseract eng+vie produces editable Word from image-only PDF',
    () async {
      final root = Directory('/tmp/pdf-word-real-ocr');
      await root.create(recursive: true);
      Pdfrx.getCacheDirectory = () => root.path;
      Pdfrx.pdfiumModulePath = File(
        'build/native_assets/linux/libpdfium.so',
      ).absolute.path;
      final font = pw.Font.ttf(
        await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
      );
      final original = pw.Document();
      original.addPage(
        pw.Page(
          pageFormat: const PdfPageFormat(600, 300, marginAll: 30),
          build: (_) => pw.Text(
            'Tiếng Việt: Đặng Thị Ánh\nOffline English OCR test 2026',
            style: pw.TextStyle(font: font, fontSize: 24),
          ),
        ),
      );
      final native = await PdfDocument.openData(await original.save());
      final rendered = await native.pages.single.render(
        fullWidth: 1800,
        fullHeight: 900,
      );
      expect(rendered, isNotNull);
      final image = img.Image.fromBytes(
        width: rendered!.width,
        height: rendered.height,
        bytes: rendered.pixels.buffer,
        numChannels: 4,
        order: img.ChannelOrder.bgra,
      );
      final png = Uint8List.fromList(img.encodePng(image));
      rendered.dispose();
      await native.dispose();
      final scan = pw.Document();
      scan.addPage(
        pw.Page(
          pageFormat: const PdfPageFormat(600, 300, marginAll: 0),
          build: (_) => pw.Image(pw.MemoryImage(png)),
        ),
      );
      final source = File('${root.path}/scan.pdf');
      await source.writeAsBytes(await scan.save());
      final before = await source.readAsBytes();
      final result = await PdfWordService(
        ocr: HostFixtureOcr(root),
        initialize: () async {},
      ).convert(source.path);
      expect(result.pages, [PdfWordPageKind.scan]);
      final package = validatedDocxPackage(result.bytes),
          text = DocxDocument(validatedDocxPackage(result.bytes)).plainText;
      expect(text, contains('Tiếng Việt'));
      expect(text, contains('Đặng Thị'));
      expect(
        result.warnings,
        contains('ocr-check-text'),
      ); // OCR can miss the accent in Ánh; do not fabricate a correction.expect(text,contains('Offline English OCR test 2026'));
      expect(
        package.partNames.where((n) => n.startsWith('word/media/')),
        isEmpty,
      );
      expect(await source.readAsBytes(), before);
      await File('${root.path}/scan.docx').writeAsBytes(result.bytes);
    },
    skip: !const bool.fromEnvironment('RUN_HOST_OCR'),
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

import 'dart:convert';
import 'dart:io';
import 'package:image/image.dart' as img;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;
import 'package:xml/xml.dart';
import 'package:document_app/src/services/pdf_word/pdf_word_service.dart';
import 'package:document_app/src/services/pdf_word/pdf_word_ocr.dart';
import 'package:document_app/engines/docx/src/drawing/docx_drawing_codec.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/engines/docx/src/docx_document.dart';
import 'package:document_app/engines/docx/src/docx_file_store.dart';
import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:document_app/engines/docx/src/web/offline_word_server.dart';
import 'pdf_word_test_bootstrap.dart';

class _UnavailableOcr implements PdfWordOcr {
  @override
  bool get supported => false;

  @override
  Future<PdfWordOcrResult> recognize(
    Uint8List png,
    int width,
    int height,
    double pageWidth,
    double pageHeight,
    PdfWordCancellation cancel,
  ) async => throw const PdfWordFailure('offline-ocr-unavailable');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'scientific PDF→DOCX opens, edits, preserves, saves and reopens twice in real editor',
    () async {
      final root = await configurePdfWordTestEnvironment('pdf-word-browser-');
      addTearDown(() => root.delete(recursive: true));
      final fontData = await rootBundle.load(
        'assets/fonts/NotoSans-Regular.ttf',
      );
      final font = sf.PdfTrueTypeFont(fontData.buffer.asUint8List(), 10);
      final illustration = img.Image(width: 160, height: 80)
        ..clear(img.ColorRgb8(30, 90, 180));
      final scanned = img.Image(width: 700, height: 990)
        ..clear(img.ColorRgb8(255, 255, 255));
      img.drawString(
        scanned,
        'SCANNED SCIENTIFIC PAGE',
        font: img.arial24,
        x: 24,
        y: 60,
        color: img.ColorRgb8(0, 0, 0),
      );
      img.drawString(
        scanned,
        'x^2 + y^2 = z^2',
        font: img.arial48,
        x: 24,
        y: 390,
        color: img.ColorRgb8(0, 0, 0),
      );
      img.drawString(
        scanned,
        'Integral x dx; sum i=1..n; sqrt(2)',
        font: img.arial24,
        x: 24,
        y: 760,
        color: img.ColorRgb8(0, 0, 0),
      );
      final scannedPng = Uint8List.fromList(img.encodePng(scanned));
      const mathCorpus = <String>[
        'Greek: α + β = γ',
        'Powers: x² + y₁ = z₀',
        'Fractions: 1/2 and ½',
        'Integral: x dx',
        'Summation: i = 1 to n',
        'Roots: sqrt(2)',
        'Matrix: [1 2; 3 4]',
        'Limit: lim x->0 sin(x)/x = 1',
        'Units: 3.2 µg mL⁻¹; 37 °C',
        'Chemistry: H₂O + CO₂ = H₂CO₃',
        'Inline equation: E = mc²',
        'Display equation: ΔG = ΔH - TΔS',
      ];
      final pdf = sf.PdfDocument();
      pdf.pageSettings.margins.all = 28;
      final page = pdf.pages.add();
      var y = 34.0;
      void line(String value) {
        page.graphics.drawString(
          value,
          font,
          bounds: Rect.fromLTWH(30, y, 540, 16),
        );
        y += 19;
      }

      line('PDF HEADER: English editable scientific PDF');
      line('Tiếng Việt: Đặng Thị Ánh và tiếng Việt có dấu');
      line('Line one with paragraph break');
      line('Line two remains separate');
      for (final value in mathCorpus) {
        line(value);
      }
      for (final (value, x, y) in [
        ('Left column first paragraph', 30.0, 360.0),
        ('Right column first paragraph', 330.0, 360.0),
        ('Left column second paragraph', 30.0, 382.0),
        ('Right column second paragraph', 330.0, 382.0),
      ]) {
        page.graphics.drawString(
          value,
          font,
          bounds: Rect.fromLTWH(x, y, 240, 16),
        );
      }
      const left = 30.0, top = 420.0, columnWidth = 160.0, rowHeight = 24.0;
      for (var row = 0; row <= 3; row++) {
        page.graphics.drawLine(
          sf.PdfPens.black,
          Offset(left, top + row * rowHeight),
          Offset(left + 2 * columnWidth, top + row * rowHeight),
        );
      }
      for (var column = 0; column <= 2; column++) {
        page.graphics.drawLine(
          sf.PdfPens.black,
          Offset(left + column * columnWidth, top),
          Offset(left + column * columnWidth, top + 3 * rowHeight),
        );
      }
      const table = [
        ['Analyte', 'Result'],
        ['H₂O', '1.0 mol/L'],
        ['CO₂', '420 ppm'],
      ];
      for (var row = 0; row < table.length; row++) {
        for (var column = 0; column < table[row].length; column++) {
          page.graphics.drawString(
            table[row][column],
            font,
            bounds: Rect.fromLTWH(
              left + column * columnWidth + 5,
              top + row * rowHeight + 5,
              columnWidth - 10,
              14,
            ),
          );
        }
      }
      page.graphics.drawImage(
        sf.PdfBitmap(Uint8List.fromList(img.encodePng(illustration))),
        const Rect.fromLTWH(30, 520, 80, 40),
      );
      page.graphics.drawString(
        'PDF FOOTER: source footer text',
        font,
        bounds: const Rect.fromLTWH(30, 805, 540, 20),
      );
      final scannedPage = pdf.pages.add();
      scannedPage.graphics.drawImage(
        sf.PdfBitmap(scannedPng),
        const Rect.fromLTWH(0, 0, 595, 842),
      );
      final input = File('${root.path}/source.pdf');
      await input.writeAsBytes(await pdf.save());
      pdf.dispose();
      final original = await input.readAsBytes();
      final converted = await PdfWordService(
        ocr: _UnavailableOcr(),
        initialize: () async {},
      ).convert(input.path);
      const rendererOutput = String.fromEnvironment('PDF_WORD_RENDERER_OUTPUT');
      expect(converted.pages, [PdfWordPageKind.mixed, PdfWordPageKind.scan]);
      expect(converted.warnings, contains('math-symbols-kept-as-text'));
      expect(converted.warnings, contains('ocr-unavailable-image-fallback'));
      var bytes = prepareDrawingDocument(converted.bytes).bytes;
      final convertedPackage = validatedDocxPackage(bytes);
      final convertedText = _normalize(
        DocxDocument(convertedPackage).plainText,
      );
      expect(
        convertedText,
        contains('pdf header: english editable scientific pdf'),
      );
      expect(convertedText, contains('tiếng việt: đặng thị ánh'));
      expect(convertedText, contains('pdf footer: source footer text'));
      expect(
        convertedText.indexOf('left column second paragraph'),
        lessThan(convertedText.indexOf('right column first paragraph')),
      );
      for (final line in mathCorpus) {
        expect(
          convertedText,
          contains(_normalize(line)),
          reason: 'Converted DOCX lost source math text: $line',
        );
      }
      expect(convertedText, contains('h₂o'));
      expect(convertedText, contains('co₂'));
      final convertedXml = convertedPackage.readXml('word/document.xml');
      expect(convertedXml.findAllElements('w:tbl'), hasLength(1));
      final convertedCells = convertedXml
          .findAllElements('w:tc')
          .map((cell) => _normalize(cell.innerText))
          .toList();
      expect(convertedCells, [
        'analyte',
        'result',
        'h₂o',
        '1.0 mol/l',
        'co₂',
        '420 ppm',
      ]);
      expect(convertedXml.findAllElements('m:oMath'), isEmpty);
      expect(convertedXml.findAllElements('m:oMathPara'), isEmpty);
      final convertedMedia = convertedPackage.partNames
          .where(
            (name) => name.startsWith('word/media/') && !name.endsWith('/'),
          )
          .toList();
      expect(convertedMedia, hasLength(2));
      final fallbackImage = img.decodePng(
        convertedPackage.partBytes(convertedMedia.last),
      );
      expect(fallbackImage, isNotNull);
      expect(fallbackImage!.width, greaterThan(500));
      expect(
        (fallbackImage.width / fallbackImage.height - 595 / 842).abs(),
        lessThan(0.01),
      );

      for (final pass in [1, 2]) {
        final controller = OfflineWordController(sourceBytes: bytes);
        final server = OfflineWordServer(
          bytes,
          exports: controller.exportInbox,
        );
        await server.start();
        controller.receive('{"type":"ready"}');
        controller.attach((script) async {
          final run = await Process.run('node', [
            'tools/word_editor/tests/pdf-word-client.mjs',
            server.uri.toString(),
            script,
            '$pass',
          ]);
          if (run.exitCode != 0) {
            throw StateError('browser fixture: ${run.stderr}');
          }
          final messages =
              (jsonDecode(run.stdout.toString()) as Map)['messages'] as List;
          for (final message in messages) {
            controller.receive(jsonEncode(message));
          }
        }, exportBase: server.uri);
        try {
          final exported = await controller.exportDocument();
          final target = File('${root.path}/saved.docx');
          await const DocxFileStore().write(target.uri, exported.bytes);
          bytes = await const DocxFileStore().read(target.uri);
          final savedPackage = validatedDocxPackage(bytes);
          final text = _normalize(DocxDocument(savedPackage).plainText);
          expect(text, contains('pdf header: english editable scientific pdf'));
          expect(text, contains('pdf footer: source footer text'));
          expect(
            text.indexOf('left column second paragraph'),
            lessThan(text.indexOf('right column first paragraph')),
          );
          expect(text, contains('tiếng việt: đặng thị ánh'));
          for (final line in mathCorpus) {
            expect(
              text,
              contains(_normalize(line)),
              reason: 'Editor save/reopen $pass lost source math text: $line',
            );
          }
          final savedXml = savedPackage.readXml('word/document.xml');
          expect(savedXml.findAllElements('w:tbl'), hasLength(1));
          final savedCells = savedXml
              .findAllElements('w:tc')
              .map((cell) => _normalize(cell.innerText))
              .toList();
          expect(savedCells, convertedCells);
          expect(savedXml.findAllElements('m:oMath'), isEmpty);
          expect(savedXml.findAllElements('m:oMathPara'), isEmpty);
          final savedMedia = savedPackage.partNames
              .where(
                (name) => name.startsWith('word/media/') && !name.endsWith('/'),
              )
              .toList();
          expect(savedMedia, hasLength(2));
          final savedFallback = img.decodePng(
            savedPackage.partBytes(savedMedia.last),
          );
          expect(savedFallback, isNotNull);
          expect(savedFallback!.width, greaterThan(500));
          expect(
            (savedFallback.width / savedFallback.height - 595 / 842).abs(),
            lessThan(0.01),
          );
          for (var i = 1; i <= pass; i++) {
            expect(text, contains('pdfword-edit-$i'));
          }
        } finally {
          controller.dispose();
          await server.close();
        }
      }
      if (rendererOutput.isNotEmpty) {
        await File(rendererOutput).writeAsBytes(bytes, flush: true);
      }
      expect(await input.readAsBytes(), original);
    },
    skip: !const bool.fromEnvironment('RUN_PDF_WORD_BROWSER'),
    timeout: const Timeout(Duration(minutes: 4)),
  );
}

String _normalize(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

import 'package:pdf_document/pdf_document.dart' as parser;
import 'package:xml/xml.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;
import 'package:image/image.dart' as img;
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/src/services/pdf_word/pdf_word_service.dart';
import 'package:document_app/src/services/pdf_word/pdf_word_ocr.dart';
import 'pdf_word_test_bootstrap.dart';

const _performanceOutput = String.fromEnvironment('PDF_WORD_PERF_OUTPUT_DIR');

class TestOcr implements PdfWordOcr {
  TestOcr({
    this.supported = true,
    this.empty = false,
    this.math = false,
    this.gate,
  });
  @override
  final bool supported;
  final bool empty, math;
  final Completer<void>? gate;
  int calls = 0;
  @override
  Future<PdfWordOcrResult> recognize(
    Uint8List png,
    int width,
    int height,
    double pw,
    double ph,
    PdfWordCancellation cancel,
  ) async {
    calls++;
    await gate?.future;
    cancel.check();
    if (empty) return const PdfWordOcrResult([]);
    if (math) {
      return const PdfWordOcrResult([
        WordGlyph('x2+y2=z2', WordBox(30, 40, 150, 12)),
      ], lowConfidence: true);
    }
    return const PdfWordOcrResult([
      WordGlyph('OCR scan Việt', WordBox(30, 40, 150, 12)),
    ], lowConfidence: true);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late ByteData fontData;
  setUpAll(() async {
    root = await configurePdfWordTestEnvironment('pdf-word-acceptance-');
    addTearDown(() => root.delete(recursive: true));
    if (_performanceOutput.isNotEmpty) {
      await Directory(_performanceOutput).create(recursive: true);
    }
    fontData = await rootBundle.load('assets/fonts/NotoSans-Regular.ttf');
  });
  Future<File> pdf(String name, List<pw.Widget> pages) async {
    final document = pw.Document();
    for (final widget in pages) {
      document.addPage(
        pw.Page(pageFormat: PdfPageFormat.a4, build: (_) => widget),
      );
    }
    return File('${root.path}/$name.pdf')
      ..writeAsBytesSync(await document.save());
  }

  pw.Widget text(String value) =>
      pw.Text(value, style: pw.TextStyle(font: pw.Font.ttf(fontData)));
  Uint8List scanImage() {
    final image = img.Image(width: 800, height: 240)
      ..clear(img.ColorRgb8(255, 255, 255));
    img.drawString(
      image,
      'OFFLINE SCAN TEST',
      font: img.arial48,
      x: 30,
      y: 70,
      color: img.ColorRgb8(0, 0, 0),
    );
    return Uint8List.fromList(img.encodePng(image));
  }

  PdfWordService service(TestOcr ocr) =>
      PdfWordService(ocr: ocr, initialize: () async {});
  test(
    'mixed pages classify individually, no text+OCR duplication, blank stays a section',
    () async {
      final source = await pdf('mixed', [
        text('Text Việt first'),
        pw.Image(pw.MemoryImage(scanImage())),
        pw.SizedBox(),
        text('Last text'),
      ]);
      final original = await source.readAsBytes(),
          ocr = TestOcr(),
          progress = <PdfWordProgress>[];
      final result = await service(
        ocr,
      ).convert(source.path, onProgress: progress.add);
      expect(result.pages, [
        PdfWordPageKind.text,
        PdfWordPageKind.scan,
        PdfWordPageKind.blank,
        PdfWordPageKind.text,
      ]);
      expect(ocr.calls, 1);
      final package = validatedDocxPackage(result.bytes),
          value = DocxDocument(package).plainText;
      expect('Text Việt first'.allMatches(value), hasLength(1), reason: value);
      expect('OCR scan Việt'.allMatches(value), hasLength(1));
      expect(value.indexOf('Text Việt'), lessThan(value.indexOf('OCR scan')));
      expect(value.indexOf('OCR scan'), lessThan(value.indexOf('Last text')));
      expect(
        package.readXml('word/document.xml').findAllElements('w:sectPr'),
        hasLength(4),
      );
      expect(result.warnings, contains('ocr-low-confidence'));
      expect(await source.readAsBytes(), original);
      expect(progress.last.stage, PdfWordStage.building);
      await File('${root.path}/mixed.docx').writeAsBytes(result.bytes);
    },
  );
  test(
    'scan fallback preserves a nonblank page when OCR is unavailable or empty',
    () async {
      final source = await pdf('scan', [pw.Image(pw.MemoryImage(scanImage()))]);
      final unsupported = await service(
        TestOcr(supported: false),
      ).convert(source.path);
      expect(unsupported.pages, [PdfWordPageKind.scan]);
      expect(
        validatedDocxPackage(unsupported.bytes).partNames,
        contains('word/media/picture1.png'),
      );
      expect(unsupported.warnings, contains('ocr-unavailable-image-fallback'));

      final empty = await service(TestOcr(empty: true)).convert(source.path);
      expect(empty.pages, [PdfWordPageKind.scan]);
      expect(
        validatedDocxPackage(empty.bytes).partNames,
        contains('word/media/picture1.png'),
      );
      expect(empty.warnings, contains('ocr-empty-image-fallback'));

      final math = await service(TestOcr(math: true)).convert(source.path);
      expect(math.pages, [PdfWordPageKind.scan]);
      expect(
        validatedDocxPackage(math.bytes).partNames,
        contains('word/media/picture1.png'),
      );
      expect(math.warnings, contains('ocr-low-confidence-math-image-fallback'));
      final blank = await pdf('blank', [pw.SizedBox()]);
      await expectLater(
        service(TestOcr()).convert(blank.path),
        throwsA(
          isA<PdfWordFailure>().having(
            (e) => e.code,
            'code',
            'no-editable-text',
          ),
        ),
      );
      final corrupt = File('${root.path}/corrupt.pdf');
      await corrupt.writeAsString('%PDF broken');
      await expectLater(
        service(TestOcr()).convert(corrupt.path),
        throwsA(
          isA<PdfWordFailure>().having(
            (e) => e.code,
            'code',
            'invalid-or-unsupported-pdf',
          ),
        ),
      );
    },
  );
  test(
    'cancel during OCR waits for recognition and prevents later build',
    () async {
      final source = await pdf('cancel', [
        pw.Image(pw.MemoryImage(scanImage())),
      ]);
      final gate = Completer<void>(),
          ocr = TestOcr(gate: gate),
          cancel = PdfWordCancellation();
      final pending = service(ocr).convert(source.path, cancellation: cancel);
      final cancelled = expectLater(pending, throwsA(isA<PdfWordCancelled>()));
      for (var i = 0; ocr.calls == 0 && i < 500; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(ocr.calls, 1);
      cancel.cancel();
      gate.complete();
      await cancelled;
      await expectLater(
        service(TestOcr()).convert(source.path, cancellation: cancel),
        throwsA(isA<PdfWordCancelled>()),
      );
      await expectLater(
        PdfWordService(
          initialize: () async {},
          deadline: Duration.zero,
        ).convert(source.path),
        throwsA(
          isA<PdfWordFailure>().having(
            (e) => e.code,
            'code',
            'deadline-exceeded',
          ),
        ),
      );
    },
  );
  test('damaged text layer uses OCR only, not both sources', () async {
    final source = await pdf('damaged', [text('� � � � � broken mapping')]);
    final ocr = TestOcr();
    final result = await service(ocr).convert(source.path);
    expect(result.pages, [PdfWordPageKind.damagedText]);
    expect(ocr.calls, 1);
    expect(
      DocxDocument(validatedDocxPackage(result.bytes)).plainText,
      'OCR scan Việt',
    );
  });
  test(
    'password correct/wrong, landscape, rotation, geometry columns and grid',
    () async {
      final document = sf.PdfDocument();
      document.pageSettings.margins.all = 0;
      final p = document.pages.add(),
          f = sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 12);
      p.graphics.drawString(
        'FULL WIDTH TITLE',
        f,
        bounds: const Rect.fromLTWH(25, 10, 500, 20),
      );
      // Deliberately paint right column first.
      p.graphics.drawString(
        'RIGHT ONE.',
        f,
        bounds: const Rect.fromLTWH(330, 50, 200, 20),
      );
      p.graphics.drawString(
        'RIGHT TWO.',
        f,
        bounds: const Rect.fromLTWH(330, 90, 200, 20),
      );
      p.graphics.drawString(
        'LEFT ONE.',
        f,
        bounds: const Rect.fromLTWH(25, 50, 200, 20),
      );
      p.graphics.drawString(
        'LEFT TWO.',
        f,
        bounds: const Rect.fromLTWH(25, 90, 200, 20),
      );
      final grid = document.pages.add();
      for (final y in [30.0, 80.0, 130.0]) {
        grid.graphics.drawLine(sf.PdfPens.black, Offset(30, y), Offset(230, y));
      }
      for (final x in [30.0, 130.0, 230.0]) {
        grid.graphics.drawLine(sf.PdfPens.black, Offset(x, 30), Offset(x, 130));
      }
      for (final (value, x, y) in [
        ('A', 40.0, 40.0),
        ('B', 140.0, 40.0),
        ('C', 40.0, 90.0),
        ('D', 140.0, 90.0),
      ]) {
        grid.graphics.drawString(value, f, bounds: Rect.fromLTWH(x, y, 40, 20));
      }
      final bytes = Uint8List.fromList(await document.save());
      document.dispose();
      final source = File('${root.path}/geometry.pdf');
      await source.writeAsBytes(bytes);
      final converted = await service(TestOcr()).convert(source.path);
      final xml = validatedDocxPackage(
            converted.bytes,
          ).readXml('word/document.xml'),
          value = DocxDocument(validatedDocxPackage(converted.bytes)).plainText;
      expect(value.indexOf('LEFT TWO.'), lessThan(value.indexOf('RIGHT ONE.')));
      expect(xml.findAllElements('w:tbl'), hasLength(1));
      expect(xml.findAllElements('w:tc'), hasLength(4));
      await File('${root.path}/geometry.docx').writeAsBytes(converted.bytes);
      final locked = sf.PdfDocument(inputBytes: bytes);
      locked.security.userPassword = 'secret';
      final encrypted = File('${root.path}/locked.pdf');
      await encrypted.writeAsBytes(await locked.save());
      locked.dispose();
      await expectLater(
        service(TestOcr()).convert(encrypted.path, password: 'wrong'),
        throwsA(
          isA<PdfWordFailure>().having(
            (e) => e.code,
            'code',
            'password-required-or-incorrect',
          ),
        ),
      );
      expect(
        (await service(
          TestOcr(),
        ).convert(encrypted.path, password: 'secret')).pages,
        hasLength(2),
      );
      final landscape = sf.PdfDocument();
      landscape.pageSettings.orientation = sf.PdfPageOrientation.landscape;
      landscape.pages.add().graphics.drawString(
        'LANDSCAPE',
        sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 12),
      );
      final landscapeFile = File('${root.path}/landscape.pdf');
      await landscapeFile.writeAsBytes(await landscape.save());
      landscape.dispose();
      final landscapeResult = await service(
        TestOcr(),
      ).convert(landscapeFile.path);
      final size = validatedDocxPackage(
        landscapeResult.bytes,
      ).readXml('word/document.xml').findAllElements('w:pgSz').single;
      expect(
        int.parse(size.getAttribute('w:w')!),
        greaterThan(int.parse(size.getAttribute('w:h')!)),
      );
    },
  );
  test(
    'illustration stays a separate inline image and native rotation is respected',
    () async {
      final image = img.Image(width: 160, height: 80)
        ..clear(img.ColorRgb8(10, 80, 180));
      final source = await pdf('illustration', [
        pw.Column(
          children: [
            text('Illustration text'),
            pw.SizedBox(height: 24),
            pw.Image(
              pw.MemoryImage(img.encodePng(image)),
              width: 160,
              height: 80,
            ),
          ],
        ),
      ]);
      final result = await service(TestOcr()).convert(source.path);
      expect(result.pages, [PdfWordPageKind.mixed]);
      final package = validatedDocxPackage(result.bytes);
      expect(
        package.partNames.where((n) => n.startsWith('word/media/')),
        hasLength(1),
      );
      expect(
        package.readXml('word/document.xml').findAllElements('w:drawing'),
        hasLength(1),
      );
      expect(DocxDocument(package).plainText, contains('Illustration text'));
      await File('${root.path}/illustration.docx').writeAsBytes(result.bytes);
      final document = sf.PdfDocument();
      document.pageSettings.margins.all = 0;
      final page = document.pages.add();
      page.rotation = sf.PdfPageRotateAngle.rotateAngle90;
      page.graphics.drawString(
        'ROTATED PAGE',
        sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 12),
        bounds: const Rect.fromLTWH(30, 30, 180, 20),
      );
      final file = File('${root.path}/rotated.pdf');
      final rotationSource = parser.PdfDocument.open(
        Uint8List.fromList(await document.save()),
      );
      final rotationEditor = parser.PdfEditor(rotationSource)
        ..rotatePages([0], 90);
      await file.writeAsBytes(rotationEditor.save());
      document.dispose();
      final rotated = await service(TestOcr()).convert(file.path);
      final size = validatedDocxPackage(
        rotated.bytes,
      ).readXml('word/document.xml').findAllElements('w:pgSz').single;
      expect(
        int.parse(size.getAttribute('w:w')!),
        greaterThan(int.parse(size.getAttribute('w:h')!)),
      );
      expect(
        DocxDocument(
          validatedDocxPackage(rotated.bytes),
        ).plainText.replaceAll(RegExp(r'\s+'), ''),
        contains('ROTATEDPAGE'),
      );
    },
  );
  for (final count in [1, 10, 49, 50, 100]) {
    test(
      '$count page native PDFium conversion keeps all page markers',
      () async {
        final source = await pdf('text-$count', [
          for (var i = 1; i <= count; i++)
            text('PAGE-$i Tiếng Việt Hello Word'),
        ]);
        final watch = Stopwatch()..start();
        final rssBefore = ProcessInfo.currentRss;
        final result = await service(TestOcr()).convert(source.path);
        final millis = watch.elapsedMilliseconds;
        final rssAfter = ProcessInfo.currentRss;
        final xml = validatedDocxPackage(
          result.bytes,
        ).readXml('word/document.xml');
        expect(result.pages, hasLength(count));
        expect(xml.findAllElements('w:sectPr'), hasLength(count));
        final actual = DocxDocument(
          validatedDocxPackage(result.bytes),
        ).plainText;
        for (var i = 1; i <= count; i++) {
          expect(
            'PAGE-$i Tiếng Việt Hello Word'.allMatches(actual),
            hasLength(1),
            reason: actual,
          );
        }
        await File('${root.path}/text-$count.docx').writeAsBytes(result.bytes);
        final metrics = jsonEncode({
          'pages': count,
          'inputBytes': await source.length(),
          'outputBytes': result.bytes.length,
          'milliseconds': millis,
          'hostRssBefore': rssBefore,
          'hostRssAfter': rssAfter,
          'peakRssMeasured': false,
          'engine': '${Platform.operatingSystem} PDFium; no native OCR',
        });
        await File(
          '${root.path}/text-$count.metrics.json',
        ).writeAsString(metrics);
        if (_performanceOutput.isNotEmpty) {
          await File(
            '$_performanceOutput/text-$count.metrics.json',
          ).writeAsString(metrics);
        }
      },
    );
  }
}

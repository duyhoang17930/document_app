import 'dart:io';
import 'dart:typed_data';
import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/engines/pdf/src/pdf_text_redaction.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart' as viewer;
import 'package:pdf_document/pdf_document.dart' as model;
import 'package:pdf_cos/pdf_cos.dart' as cos;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;
import '../pdf_word/pdf_word_test_bootstrap.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory cache;
  setUpAll(() async {
    cache = await configurePdfWordTestEnvironment('text-redaction-');
  });
  tearDownAll(() async {
    await cache.delete(recursive: true);
  });

  test(
    'embedded Unicode fonts are rejected without deleting neighboring text',
    () async {
      final font = pw.Font.ttf(
        ByteData.sublistView(
          await File('assets/fonts/NotoSans-Regular.ttf').readAsBytes(),
        ),
      );
      final fixture = pw.Document()
        ..addPage(
          pw.Page(
            build: (_) => pw.Text(
              'GIỮ BÍMẬT ANTOÀN',
              style: pw.TextStyle(font: font, fontSize: 18),
            ),
          ),
        );
      final adapter = PdfEditingMutationAdapter(await fixture.save());
      final before = adapter.bytes;
      final input = await viewer.PdfDocument.openData(before);
      final text = await input.pages.single.loadStructuredText();
      final start = text.fullText.indexOf('BÍMẬT');
      expect(start, greaterThanOrEqualTo(0));
      final regions = pdfTextRedactionRegions([
        viewer.PdfPageTextRange(
          pageText: text,
          start: start,
          end: start + 'BÍMẬT'.length,
        ),
      ], adapter.pageTextBounds);
      await input.dispose();
      expect(
        () => adapter.applyRedactions(textRegions: regions),
        throwsA(isA<UnsupportedPdfRedaction>()),
      );
      expect(adapter.bytes, before);
      expect(adapter.canUndo, isFalse);
    },
  );

  test(
    'nested Form text cannot be falsely reported as securely redacted',
    () async {
      final source = sf.PdfDocument();
      final page = source.pages.add();
      page.graphics.drawString(
        'KEEP SECRET SAFE',
        sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 18),
      );
      final wrapped = sf.PdfDocument();
      final loaded = sf.PdfDocument(inputBytes: await source.save());
      wrapped.pages.add().graphics.drawPdfTemplate(
        loaded.pages[0].createTemplate(),
        Offset.zero,
      );
      final bytes = Uint8List.fromList(await wrapped.save());
      wrapped.dispose();
      loaded.dispose();
      source.dispose();
      final adapter = PdfEditingMutationAdapter(bytes);
      final input = await viewer.PdfDocument.openData(bytes);
      final text = await input.pages.single.loadStructuredText();
      final start = text.fullText.indexOf('SECRET');
      expect(start, greaterThanOrEqualTo(0));
      final regions = pdfTextRedactionRegions([
        viewer.PdfPageTextRange(pageText: text, start: start, end: start + 6),
      ], adapter.pageTextBounds);
      await input.dispose();
      expect(
        () => adapter.applyRedactions(textRegions: regions),
        throwsA(isA<UnsupportedPdfRedaction>()),
      );
      expect(adapter.bytes, bytes);
      expect(adapter.canUndo, isFalse);
    },
  );

  for (final rotation in [0, 90, 180, 270]) {
    test('text redaction respects crop origin at rotation $rotation', () async {
      final fixture = pw.Document()
        ..addPage(
          pw.Page(
            pageFormat: const pdf.PdfPageFormat(400, 240, marginAll: 30),
            build: (_) =>
                pw.Text('KEEP SECRET SAFE', style: pw.TextStyle(fontSize: 18)),
          ),
        );
      final doc = model.PdfDocument.open(await fixture.save());
      doc.page(0).dict['CropBox'] = cos.CosArray([
        cos.CosInteger(20),
        cos.CosInteger(10),
        cos.CosInteger(380),
        cos.CosInteger(230),
      ]);
      final editor = model.PdfEditor(doc)..rotatePages([0], rotation);
      final adapter = PdfEditingMutationAdapter(editor.save());
      final input = await viewer.PdfDocument.openData(adapter.bytes);
      final text = await input.pages.single.loadStructuredText();
      final start = text.fullText.indexOf('SECRET');
      expect(start, greaterThanOrEqualTo(0));
      final regions = pdfTextRedactionRegions([
        viewer.PdfPageTextRange(pageText: text, start: start, end: start + 6),
      ], adapter.pageTextBounds);
      await input.dispose();
      adapter.applyRedactions(textRegions: regions);
      final output = await viewer.PdfDocument.openData(adapter.bytes);
      final remaining = (await output.pages.single.loadText())!.fullText;
      expect(remaining, isNot(contains('SECRET')));
      expect(remaining, contains('KEEP'));
      expect(remaining, contains('SAFE'));
      await output.dispose();
    });
  }

  test(
    'selected words become opaque white while neighboring text survives',
    () async {
      final fixture = pw.Document()
        ..addPage(
          pw.Page(
            pageFormat: const pdf.PdfPageFormat(400, 240, marginAll: 30),
            build: (_) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'KEEP SECRET VISIBLE',
                  style: pw.TextStyle(fontSize: 18),
                ),
                pw.SizedBox(height: 30),
                pw.Text(
                  'SECOND TARGET SAFE',
                  style: pw.TextStyle(fontSize: 18),
                ),
              ],
            ),
          ),
        );
      final bytes = await fixture.save();
      final adapter = PdfEditingMutationAdapter(bytes);
      final input = await viewer.PdfDocument.openData(bytes);
      final text = await input.pages.single.loadStructuredText();
      final ranges = [
        for (final word in ['SECRET', 'TARGET'])
          viewer.PdfPageTextRange(
            pageText: text,
            start: text.fullText.indexOf(word),
            end: text.fullText.indexOf(word) + word.length,
          ),
      ];
      final regions = pdfTextRedactionRegions(ranges, adapter.pageTextBounds);
      expect(regions[0], hasLength(2));
      await input.dispose();
      expect(adapter.applyRedactions(textRegions: regions), isTrue);
      final output = await viewer.PdfDocument.openData(adapter.bytes);
      final remaining = (await output.pages.single.loadText())!.fullText;
      expect(remaining, isNot(contains('SECRET')));
      expect(remaining, isNot(contains('TARGET')));
      for (final word in ['KEEP', 'VISIBLE', 'SECOND', 'SAFE']) {
        expect(remaining, contains(word));
      }
      expect(
        model.PdfDocument.open(adapter.bytes).page(0).annotations,
        isEmpty,
      );
      final image = (await output.pages.single.render(
        fullWidth: 800,
        fullHeight: 480,
      ))!;
      for (final rect in regions[0]!) {
        // Sample multiple interior points: white fill must cover former glyph
        // positions too, with no visible text left behind.
        for (final fraction in [.2, .5, .8]) {
          final x = ((rect.left + rect.width * fraction) * 2).round();
          final y = ((240 - (rect.bottom + rect.height / 2)) * 2).round();
          final offset = (y * image.width + x) * 4;
          expect(image.pixels.sublist(offset, offset + 4), [
            255,
            255,
            255,
            255,
          ]);
        }
      }
      image.dispose();
      await output.dispose();
      adapter.undo();
      final restored = await viewer.PdfDocument.openData(adapter.bytes);
      expect(
        (await restored.pages.single.loadText())!.fullText,
        contains('SECRET'),
      );
      await restored.dispose();
    },
  );

  test('area redaction fills its full rectangle white', () async {
    final fixture = pw.Document()
      ..addPage(
        pw.Page(
          pageFormat: const pdf.PdfPageFormat(200, 200, marginAll: 0),
          build: (_) =>
              pw.Container(color: pdf.PdfColors.grey, width: 200, height: 200),
        ),
      );
    // Marks saved with the old black-fill setting also apply as white.
    final old = model.PdfDocument.open(await fixture.save());
    final editor = model.PdfEditor(old)
      ..addRedaction(0, [
        const model.PdfRect(20, 40, 120, 100),
      ], fillColor: 0x000000);
    final adapter = PdfEditingMutationAdapter(editor.save());
    adapter.applyRedactions();
    final output = await viewer.PdfDocument.openData(adapter.bytes);
    final image = (await output.pages.single.render(
      fullWidth: 200,
      fullHeight: 200,
    ))!;
    for (var y = 102; y < 158; y += 10) {
      for (var x = 22; x < 118; x += 10) {
        final offset = (y * image.width + x) * 4;
        expect(image.pixels.sublist(offset, offset + 4), [255, 255, 255, 255]);
      }
    }
    image.dispose();
    await output.dispose();
  });
}

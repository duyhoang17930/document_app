import 'dart:typed_data';
import 'dart:ui';

import 'package:document_app/src/services/word_print_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as pdf;

Future<Uint8List> printFixture({int count = 5}) async {
  final doc = pdf.PdfDocument();
  for (var p = 1; p <= count; p++) {
    final page = doc.pages.add();
    page.graphics.drawString(
      'Source page $p',
      pdf.PdfStandardFont(pdf.PdfFontFamily.helvetica, 16),
      bounds: const Rect.fromLTWH(25, 25, 200, 40),
    );
    page.graphics.drawRectangle(
      brush: pdf.PdfBrushes.blue,
      bounds: const Rect.fromLTWH(20, 80, 80, 60),
    );
  }
  final bytes = Uint8List.fromList(await doc.save());
  doc.dispose();
  return bytes;
}

void main() {
  test(
    'range, deselection, copies and n-up preserve the selected content and paper dimensions',
    () async {
      final input = await printFixture();
      final original = Uint8List.fromList(input);
      final settings = WordPrintSettings()
        ..allPages = false
        ..firstPage = 2
        ..lastPage = 5
        ..copies = 2
        ..pagesPerSheet = 2
        ..landscape = true
        ..paper = WordPrintPaper.letter
        ..border = WordPrintBorder.doubleThin;
      settings.excluded.add(3);
      final output = pdf.PdfDocument(
        inputBytes: await buildWordPrintPdf(input, settings),
      );
      expect(output.pages.count, 4);
      for (var p = 0; p < 4; p++) {
        expect(output.pages[p].size.width, closeTo(792, 1));
        expect(output.pages[p].size.height, closeTo(612, 1));
      }
      final text = pdf.PdfTextExtractor(output).extractText();
      expect('Source page 2'.allMatches(text).length, 2);
      expect('Source page 4'.allMatches(text).length, 2);
      expect('Source page 5'.allMatches(text).length, 2);
      expect(text, isNot(contains('Source page 1')));
      expect(text, isNot(contains('Source page 3')));
      expect(input, original);
      output.dispose();
    },
  );

  test(
    'booklet pads and orders facing pages; landscape flip and scale remain valid PDF',
    () async {
      final input = await printFixture();
      final settings = WordPrintSettings()..booklet = true;
      final output = pdf.PdfDocument(
        inputBytes: await buildWordPrintPdf(input, settings),
      );
      expect(output.pages.count, 4);
      final extractor = pdf.PdfTextExtractor(output);
      final first = extractor.extractText(startPageIndex: 0, endPageIndex: 0);
      expect(first, contains('Source page 1'));
      final second = extractor.extractText(startPageIndex: 1, endPageIndex: 1);
      expect(second, contains('Source page 2'));
      final third = extractor.extractText(startPageIndex: 2, endPageIndex: 2);
      expect(third, contains('Source page 3'));
      final fourth = extractor.extractText(startPageIndex: 3, endPageIndex: 3);
      expect(fourth, contains('Source page 4'));
      expect(fourth, contains('Source page 5'));
      output.dispose();
      settings
        ..booklet = false
        ..landscape = true
        ..flip = true
        ..scale = 85;
      final rotated = pdf.PdfDocument(
        inputBytes: await buildWordPrintPdf(input, settings),
      );
      expect(rotated.pages.count, 5);
      expect(
        rotated.pages[0].size.width,
        greaterThan(rotated.pages[0].size.height),
      );
      expect(
        pdf.PdfTextExtractor(rotated).extractText(),
        contains('Source page 1'),
      );
      rotated.dispose();
    },
  );

  test('empty selection cannot produce a print job', () async {
    final settings = WordPrintSettings();
    settings.excluded.addAll([1, 2, 3, 4, 5]);
    await expectLater(
      buildWordPrintPdf(await printFixture(), settings),
      throwsFormatException,
    );
  });
}

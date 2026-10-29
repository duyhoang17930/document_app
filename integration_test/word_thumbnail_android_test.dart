import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:image/image.dart' as image;
import 'package:syncfusion_flutter_pdf/pdf.dart' as pdf;
import 'package:document_app/src/services/word_pdf/word_pdf_service.dart';
import '../test/support/word_pdf_fixture.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Word preview retains first-page image and formatting', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    await pdfrxFlutterInitialize();
    final source = await wordPdfFixture(pages: 3);
    final original = List<int>.of(source);
    const service = WordPdfService();
    final preview = await service.previewFirstPage(source);
    expect(source, original);
    final parsed = pdf.PdfDocument(inputBytes: preview);
    try {
      expect(parsed.pages.count, 1);
      final text = pdf.PdfTextExtractor(parsed).extractText();
      expect(text, contains('PAGE-01'));
      expect(text, isNot(contains('PAGE-02')));
      expect(text, contains('HEADER-ACCEPTANCE'));
    } finally {
      parsed.dispose();
    }

    final document = await PdfDocument.openData(preview);
    try {
      final page = document.pages.first;
      final rendered = await page.render(
        fullWidth: page.width * 288 / page.height,
        fullHeight: 288,
      );
      expect(rendered, isNotNull);
      final bitmap = await rendered!.createImage();
      try {
        final data = await bitmap.toByteData(format: ui.ImageByteFormat.png);
        final bytes = data!.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        final decoded = image.decodePng(bytes)!;
        var orange = 0;
        var yellow = 0;
        for (final pixel in decoded) {
          if (pixel.r > 220 && pixel.g > 80 && pixel.g < 180 && pixel.b < 60) {
            orange++;
          }
          if (pixel.r > 220 && pixel.g > 220 && pixel.b < 80) yellow++;
        }
        expect(
          orange,
          greaterThan(10),
          reason: 'Embedded picture must be visible',
        );
        expect(
          yellow,
          greaterThan(10),
          reason: 'Text highlight must be preserved',
        );
        final root = await getApplicationDocumentsDirectory();
        await File('${root.path}/word-thumbnail.png').writeAsBytes(bytes);
      } finally {
        bitmap.dispose();
        rendered.dispose();
      }
    } finally {
      await document.dispose();
    }

    // A thumbnail must never populate the full-export cache with one page.
    final exported = pdf.PdfDocument(inputBytes: await service.convert(source));
    try {
      expect(exported.pages.count, 3);
      expect(pdf.PdfTextExtractor(exported).extractText(), contains('PAGE-03'));
    } finally {
      exported.dispose();
    }

    final background = service.previewFirstPage(source);
    final cancelled = expectLater(background, throwsA(isA<WordPdfCancelled>()));
    final foreground = await service.convert(source);
    await cancelled;
    final afterCancellation = pdf.PdfDocument(inputBytes: foreground);
    try {
      expect(afterCancellation.pages.count, 3);
    } finally {
      afterCancellation.dispose();
    }
  }, timeout: const Timeout(Duration(minutes: 8)));
}

import 'dart:io';
import 'package:document_app/src/services/word_pdf/word_pdf_codec.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_service.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_prepare.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as pdf;
import '../support/word_pdf_fixture.dart';

void main() {
  testWidgets(
    'local desktop renderer retains Unicode, tables and mixed pages',
    (tester) async {
      await tester.runAsync(() async {
        final source = await wordPdfFixture(mixed: true);
        final root = Directory('/tmp/document-app-pdf-acceptance');
        await root.create(recursive: true);
        await File('${root.path}/mixed.docx').writeAsBytes(source);
        final original = List<int>.of(source);
        const service = WordPdfService();
        final output = await service.convert(source);
        expect(source, original);
        expect(validateWordPdf(output), 3);
        final doc = pdf.PdfDocument(inputBytes: output);
        final text = pdf.PdfTextExtractor(doc).extractText();
        for (var i = 1; i <= 3; i++) {
          expect(text, contains('PAGE-0$i'));
        }
        expect(text, contains('Tiếng Việt'));
        expect(text, contains('MERGED-CELL-2'));
        expect(text, contains('HEADER-ACCEPTANCE'));
        expect(doc.pages[0].size.width, lessThan(doc.pages[0].size.height));
        expect(doc.pages[1].size.width, greaterThan(doc.pages[1].size.height));
        doc.dispose();
        await File('${root.path}/desktop-mixed.pdf').writeAsBytes(output);
        final plain = await wordPdfFixture();
        await File('${root.path}/three.docx').writeAsBytes(plain);
        final second = await service.convert(plain);
        expect(validateWordPdf(second), 3);
        await File('${root.path}/desktop-three.pdf').writeAsBytes(second);
        final long = await wordPdfFixture(pages: 12, longTable: true);
        final breakInk = await wordPdfFixture(breakOnlyInk: true);
        await File('${root.path}/long.docx').writeAsBytes(long);
        for (final entry in {
          'three': plain,
          'mixed': source,
          'long': long,
          'break': breakInk,
        }.entries) {
          final prepared = prepareWordPdfDocument(entry.value);
          await File(
            '${root.path}/${entry.key}-render.docx',
          ).writeAsBytes(prepared.bytes);
          await File(
            '${root.path}/${entry.key}-ink.json',
          ).writeAsString(prepared.ink!);
        }
        final cancelled = WordPdfCancellation()..cancel();
        await expectLater(
          service.convert(plain, cancellation: cancelled),
          throwsA(isA<WordPdfCancelled>()),
        );
      });
    },
    skip:
        !Platform.isLinux ||
        !File('/usr/lib/libreoffice/program/soffice.bin').existsSync(),
  );
}

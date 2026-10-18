import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as pdf;
import 'package:document_app/src/services/word_pdf/word_pdf_service.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_codec.dart';
import '../test/support/word_pdf_fixture.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'native offline PDF has all pages, Vietnamese text, image/table/ink and repeat/cancel works',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Text('Synthetic PDF acceptance')),
        ),
      );
      final root = await getApplicationDocumentsDirectory();
      const service = WordPdfService();
      final source = await wordPdfFixture(breakOnlyInk: true);
      final before = List<int>.of(source);
      final metrics = <Map<String, num>>[];
      final progress = <WordPdfProgress>[];
      final bytes = await service.convert(
        source,
        onMetrics: metrics.add,
        onProgress: progress.add,
      );
      final rendered = progress
          .where(
            (p) => p.stage == WordPdfStage.rendering && p.totalPages != null,
          )
          .toList();
      expect(rendered.map((p) => p.completedPages), [0, 1, 2, 3]);
      expect(rendered.every((p) => p.totalPages == 3), isTrue);
      expect(progress.last.stage, WordPdfStage.validating);
      binding.reportData = {
        'native.pdf': base64Encode(bytes),
        'source.docx': base64Encode(source),
      };
      expect(source, before);
      expect(validateWordPdf(bytes), 3);
      final doc = pdf.PdfDocument(inputBytes: bytes);
      final text = pdf.PdfTextExtractor(doc).extractText();
      expect(text, contains('Tiếng Việt'));
      for (var i = 1; i <= 3; i++) {
        expect(text, contains('PAGE-${i.toString().padLeft(2, '0')}'));
      }
      expect(text, contains('MERGED-CELL-2'));
      expect(text.replaceAll(RegExp(r'\s'), ''), contains('ROW-2-003'));
      expect(text, contains('HEADER-ACCEPTANCE'));
      expect(text, contains('FOOTER'));
      doc.dispose();
      await File('${root.path}/acceptance-native.pdf').writeAsBytes(bytes);
      final second = await service.convert(source, onMetrics: metrics.add);
      expect(validateWordPdf(second), 3);
      final cancel = WordPdfCancellation();
      final pending = service.convert(source, cancellation: cancel);
      cancel.cancel();
      await expectLater(pending, throwsA(isA<WordPdfCancelled>()));
      final long = await wordPdfFixture(pages: 12, longTable: true);
      final longPdf = await service.convert(long, onMetrics: metrics.add);
      binding.reportData!.addAll({
        'long.pdf': base64Encode(longPdf),
        'metrics': metrics,
      });
      expect(validateWordPdf(longPdf), greaterThanOrEqualTo(12));
      final longDoc = pdf.PdfDocument(inputBytes: longPdf);
      final longText = pdf.PdfTextExtractor(longDoc).extractText();
      for (var i = 1; i <= 12; i++) {
        expect(longText, contains('PAGE-${i.toString().padLeft(2, '0')}'));
      }
      for (var row = 0; row < 95; row++) {
        expect(
          longText.replaceAll(RegExp(r'\s'), ''),
          contains('ROW-6-${row.toString().padLeft(3, '0')}'),
        );
      }
      longDoc.dispose();
      await File(
        '${root.path}/acceptance-native-long.pdf',
      ).writeAsBytes(longPdf);
      await File(
        '${root.path}/acceptance-metrics.json',
      ).writeAsString(jsonEncode(metrics));
    },
    timeout: const Timeout(Duration(minutes: 8)),
  );
}

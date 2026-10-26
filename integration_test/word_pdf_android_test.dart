import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as pdf;
import 'package:document_app/src/screens/word_print_sheet.dart';
import 'package:document_app/src/services/word_print_service.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_service.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_codec.dart';
import 'package:document_app/engines/docx/src/web/offline_word_server.dart';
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
      await OfflineWordServer.retainForApp();
      addTearDown(OfflineWordServer.releaseForApp);
      final root = await getApplicationDocumentsDirectory();
      const service = WordPdfService();
      final source = await wordPdfFixture(breakOnlyInk: true, marker: 'COLD-1');
      final before = List<int>.of(source);
      final metrics = <Map<String, Object>>[];
      final progress = <WordPdfProgress>[];
      final outputs = <Uint8List>[];
      Uint8List? cacheSource;
      for (var sample = 1; sample <= 5; sample++) {
        final sampleSource = sample == 1
            ? source
            : await wordPdfFixture(breakOnlyInk: true, marker: 'COLD-$sample');
        cacheSource = sampleSource;
        final sampleMetrics = <String, num>{};
        var correlationId = '';
        final watch = Stopwatch()..start();
        final output = await service.convert(
          sampleSource,
          onMetrics: sampleMetrics.addAll,
          onCorrelationId: (value) => correlationId = value,
          onProgress: sample == 1 ? progress.add : null,
        );
        final wallMs = watch.elapsedMilliseconds;
        metrics.add({
          'sample': sample,
          'correlationId': correlationId,
          'wallMs': wallMs,
          ...sampleMetrics,
        });
        expect(
          sampleMetrics['cacheHit'],
          0,
          reason: 'each cold sample uses a changed DOCX snapshot',
        );
        expect(validateWordPdf(output), 3);
        outputs.add(output);
      }
      final cacheMetrics = <String, num>{};
      final cacheWatch = Stopwatch()..start();
      final cacheHitOutput = await service.convert(
        cacheSource!,
        onMetrics: cacheMetrics.addAll,
      );
      metrics.add({
        'sample': 6,
        'kind': 'cache-hit',
        'wallMs': cacheWatch.elapsedMilliseconds,
        ...cacheMetrics,
      });
      expect(cacheMetrics['cacheHit'], 1);
      expect(validateWordPdf(cacheHitOutput), 3);
      cacheHitOutput[0] = 0;
      expect(validateWordPdf(await service.convert(cacheSource)), 3);
      final landscapeSource = await wordPdfFixture(
        breakOnlyInk: true,
        marker: 'COLD-5',
        landscape: true,
      );
      final landscapeMetrics = <String, num>{};
      final landscapePdf = await service.convert(
        landscapeSource,
        onMetrics: landscapeMetrics.addAll,
      );
      expect(landscapeMetrics['cacheHit'], 0);
      final landscapePage = inspectWordPdfPages(landscapePdf).first;
      expect(landscapePage.$1, greaterThan(landscapePage.$2));
      final marginSource = await wordPdfFixture(
        breakOnlyInk: true,
        marker: 'COLD-5',
        marginTwips: 720,
      );
      final marginMetrics = <String, num>{};
      await service.convert(marginSource, onMetrics: marginMetrics.addAll);
      expect(marginMetrics['cacheHit'], 0);
      metrics.addAll([
        {'sample': 8, 'kind': 'landscape-cache-miss', ...landscapeMetrics},
        {'sample': 9, 'kind': 'margin-cache-miss', ...marginMetrics},
      ]);
      final firstOutput = outputs.first;
      final rendered = progress
          .where(
            (p) => p.stage == WordPdfStage.rendering && p.totalPages != null,
          )
          .toList();
      expect(rendered.map((p) => p.completedPages), [0, 1, 2, 3]);
      expect(rendered.every((p) => p.totalPages == 3), isTrue);
      expect(progress.last.stage, WordPdfStage.validating);
      binding.reportData = {
        'native.pdf': base64Encode(firstOutput),
        'source.docx': base64Encode(source),
        'metrics': metrics,
      };
      expect(source, before);
      expect(validateWordPdf(firstOutput), 3);
      final doc = pdf.PdfDocument(inputBytes: firstOutput);
      final text = pdf.PdfTextExtractor(doc).extractText();
      expect(text, contains('Tiếng Việt'));
      expect(text, contains('COLD-1'));
      for (var i = 1; i <= 3; i++) {
        expect(text, contains('PAGE-${i.toString().padLeft(2, '0')}'));
      }
      expect(text, contains('MERGED-CELL-2'));
      expect(text.replaceAll(RegExp(r'\s'), ''), contains('ROW-2-003'));
      expect(text, contains('HEADER-ACCEPTANCE'));
      expect(text, contains('FOOTER'));
      doc.dispose();

      final printServiceMetrics = <Map<String, num>>[];
      final printService = WordPrintService(
        layout: (callback, _, format) async {
          expect(await callback(format), firstOutput);
          return true;
        },
      );
      for (var sample = 1; sample <= 5; sample++) {
        final watch = Stopwatch()..start();
        expect(
          await printService.print(firstOutput, 'acceptance.docx'),
          isTrue,
        );
        printServiceMetrics.add({
          'sample': sample,
          'appPrintServiceMs': watch.elapsedMilliseconds,
        });
      }

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  key: const ValueKey('open-print-preview'),
                  onPressed: () async {
                    await WordPrintSheet.show(
                      context,
                      pdf: firstOutput,
                      name: 'acceptance.docx',
                      service: printService,
                    );
                  },
                  child: const Text('Open print preview'),
                ),
              ),
            ),
          ),
        ),
      );
      final printPreviewMetrics = <Map<String, num>>[];
      for (var sample = 1; sample <= 5; sample++) {
        final watch = Stopwatch()..start();
        await tester.tap(find.byKey(const ValueKey('open-print-preview')));
        await tester.pump();
        await tester.runAsync(() async {
          final deadline = DateTime.now().add(const Duration(seconds: 30));
          while (find
                  .byKey(const ValueKey('word-print-preview'))
                  .evaluate()
                  .isEmpty &&
              DateTime.now().isBefore(deadline)) {
            await tester.pump(const Duration(milliseconds: 25));
            await Future<void>.delayed(const Duration(milliseconds: 25));
          }
        });
        expect(
          find.byKey(const ValueKey('word-print-preview')),
          findsOneWidget,
        );
        printPreviewMetrics.add({
          'sample': sample,
          'previewReadyMs': watch.elapsedMilliseconds,
        });
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
      }

      await File(
        '${root.path}/acceptance-native.pdf',
      ).writeAsBytes(firstOutput);
      final long = await wordPdfFixture(pages: 12, longTable: true);
      final cancel = WordPdfCancellation();
      final pending = service.convert(long, cancellation: cancel);
      cancel.cancel();
      await expectLater(pending, throwsA(isA<WordPdfCancelled>()));
      final longMetrics = <String, num>{};
      var longCorrelationId = '';
      final longWatch = Stopwatch()..start();
      final longPdf = await service.convert(
        long,
        onMetrics: longMetrics.addAll,
        onCorrelationId: (value) => longCorrelationId = value,
      );
      metrics.add({
        'sample': 10,
        'correlationId': longCorrelationId,
        'wallMs': longWatch.elapsedMilliseconds,
        ...longMetrics,
      });
      expect(longMetrics['cacheHit'], 0);
      binding.reportData!.addAll({
        'long.pdf': base64Encode(longPdf),
        'metrics': metrics,
        'printServiceMetrics': printServiceMetrics,
        'printPreviewMetrics': printPreviewMetrics,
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

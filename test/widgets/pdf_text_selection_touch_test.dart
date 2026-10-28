import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart' as viewer;
import 'package:pdf_document/pdf_document.dart' as model;
import 'package:document_app/engines/pdf/src/pdf_placement_overlay.dart';
import '../pdf_word/pdf_word_test_bootstrap.dart';

void main() {
  testWidgets('Mark text selects a word by touch tap and text by direct drag', (
    tester,
  ) async {
    final cache = await tester.runAsync(
      () => configurePdfWordTestEnvironment('pdf-touch-'),
    );
    final fixture = pw.Document()
      ..addPage(
        pw.Page(
          pageFormat: const pdf.PdfPageFormat(400, 240, marginAll: 30),
          build: (_) =>
              pw.Text('KEEP SECRET VISIBLE', style: pw.TextStyle(fontSize: 18)),
        ),
      );
    final bytes = await fixture.save();
    final source = PdfSource('touch-fixture.pdf', bytes);
    source.adapter.placement = const model.PdfRect(30, 40, 180, 70);
    source.adapter.addFreeText('INSERTED SECRET');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 400,
            child: PdfEditorViewer(
              source: source,
              tool: PdfCanvasTool.markText,
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 80 && !source.viewer.isReady; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 25));
    }
    expect(source.viewer.isReady, isTrue);
    await tester.pumpAndSettle();
    final page = source.viewer.document.pages.single;
    final text = (await tester.runAsync(() => page.loadStructuredText()))!;
    final start = text.fullText.indexOf('SECRET');
    final range = viewer.PdfPageTextRange(
      pageText: text,
      start: start,
      end: start + 6,
    );
    final rect = range.bounds.toRectInDocument(
      page: page,
      pageRect: source.viewer.layout.pageLayouts.single,
    );
    final point = source.viewer.documentToGlobal(rect.center)!;
    await tester.tapAt(point);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    expect(source.hasSelectedText, isTrue);
    final selected = (await tester.runAsync(
      () => source.viewer.textSelectionDelegate.getSelectedTextRanges(),
    ))!;
    expect(selected.map((range) => range.text).join(), contains('SECRET'));

    await source.viewer.textSelectionDelegate.clearTextSelection();
    await tester.pumpAndSettle();
    final from = source.viewer.documentToGlobal(
      rect.centerLeft + const Offset(1, 0),
    )!;
    final to = source.viewer.documentToGlobal(
      rect.centerRight - const Offset(1, 0),
    )!;
    final gesture = await tester.startGesture(from);
    await gesture.moveTo(Offset.lerp(from, to, .6)!);
    await gesture.moveTo(to);
    await gesture.up();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(source.hasSelectedText, isTrue);
    expect(tester.takeException(), isNull);

    // Added text is a FreeText annotation, absent from PDFium's page text.
    expect(text.fullText, isNot(contains('INSERTED')));
    final annotationRect = source.adapter.freeTextRects(0).single;
    final pageRect = source.viewer.layout.pageLayouts.single;
    final annotationDisplay = pdfDisplayRect(
      annotationRect,
      pageRect.size,
      source.adapter.pageCropBox(0),
      0,
    ).shift(pageRect.topLeft);
    await tester.tapAt(
      source.viewer.documentToGlobal(annotationDisplay.center)!,
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(source.markedTextAnnotation, isNotNull);
    expect(source.hasSelectedText, isTrue);
    final nextGesture = await tester.startGesture(from);
    await nextGesture.moveTo(Offset.lerp(from, to, .6)!);
    await nextGesture.moveTo(to);
    await nextGesture.up();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    final nativeRegions = await tester.runAsync(
      source.selectedTextRedactionRegions,
    );
    expect(nativeRegions![0], isNot([annotationRect]));
    expect(nativeRegions[0], isNotEmpty);
    await tester.tapAt(
      source.viewer.documentToGlobal(annotationDisplay.center)!,
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    final regions = await source.selectedTextRedactionRegions();
    expect(regions[0], [annotationRect]);
    expect(source.adapter.applyRedactions(textRegions: regions), isTrue);
    expect(source.adapter.freeTextRects(0), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    source.dispose();
    await tester.runAsync(() => cache!.delete(recursive: true));
  });
}

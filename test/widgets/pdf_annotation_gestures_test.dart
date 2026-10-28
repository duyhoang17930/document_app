import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/engines/pdf/src/pdf_placement_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_document/pdf_document.dart';

void main() {
  Future<PdfEditingMutationAdapter> fixture() async {
    final pdf = pw.Document()..addPage(pw.Page(build: (_) => pw.Text('Page')));
    return PdfEditingMutationAdapter(await pdf.save());
  }

  test(
    'default text rectangle follows font metrics and multiline height',
    () async {
      final adapter = await fixture();
      adapter.addFreeText('Hi');
      final short = adapter.selectedAnnotationRect!;
      expect(
        short.width,
        closeTo(PdfStandardFont.helvetica.measure('Hi', 12) + 6, .02),
      );
      expect(short.height, closeTo(18, .01));
      adapter.transformSelected(
        PdfRect(
          short.left,
          short.top - short.height * 2,
          short.left + short.width * 2,
          short.top,
        ),
      );
      expect(
        PdfDocument.open(
          adapter.bytes,
        ).page(0).annotations.single.freeTextStyle!.fontSize,
        greaterThan(12),
      );
      adapter.undo();
      expect(
        PdfDocument.open(
          adapter.bytes,
        ).page(0).annotations.single.freeTextStyle!.fontSize,
        12,
      );
      adapter.addFreeText('A longer text label');
      expect(adapter.selectedAnnotationRect!.width, greaterThan(short.width));
      adapter.addFreeText('Hi\nHi');
      expect(adapter.selectedAnnotationRect!.width, closeTo(short.width, .01));
      expect(adapter.selectedAnnotationRect!.height, greaterThan(short.height));
    },
  );

  testWidgets(
    'locked-tree selection notifications are deferred and stale taps ignored',
    (tester) async {
      final adapter = await fixture();
      adapter.addFreeText('Selected');
      var notifications = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, update) {
              return SizedBox(
                width: 300,
                height: 400,
                child: PdfAnnotationOverlay(
                  adapter: adapter,
                  pageIndex: 0,
                  onSelected: () => update(() => notifications++),
                  onChanged: () {},
                ),
              );
            },
          ),
        ),
      );
      final tap = tester
          .widgetList<GestureDetector>(
            find.descendant(
              of: find.byType(PdfAnnotationOverlay),
              matching: find.byType(GestureDetector),
            ),
          )
          .firstWhere((widget) => widget.onTap != null)
          .onTap!;
      tester.element(find.byType(PdfAnnotationOverlay)).owner!.lockState(tap);
      expect(notifications, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(notifications, 1);
      adapter.selectAnnotation(0, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      tap();
      await tester.pump();
      expect(adapter.selectedAnnotationIndex, 0);
      expect(notifications, 1);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'insert selects item at visual top-left on every page rotation',
    () async {
      for (final rotation in [0, 90, 180, 270]) {
        final adapter = await fixture();
        for (var angle = 0; angle < rotation; angle += 90) {
          adapter.rotateCurrentPage();
        }
        adapter.addFreeText('Inserted');
        expect(adapter.selectedAnnotationIndex, 0);
        final crop = adapter.pageCropBox();
        final size = rotation % 180 == 0
            ? Size(crop.width, crop.height)
            : Size(crop.height, crop.width);
        final display = pdfDisplayRect(
          adapter.selectedAnnotationRect!,
          size,
          crop,
          rotation,
        );
        expect(display.left, closeTo(24, .01));
        expect(display.top, closeTo(24, .01));
        adapter.deleteSelected();
        expect(adapter.hasAnnotations, isFalse);
      }
    },
  );

  for (final moveAfterPinch in [false, true]) {
    testWidgets(
      'selection outline, drag, pinch, delete and undo (continue: $moveAfterPinch)',
      (tester) async {
        final adapter = await fixture();
        adapter.addFreeText('Drag me', rect: const PdfRect(100, 400, 300, 600));
        final crop = adapter.pageCropBox();
        var commits = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: crop.width / 2,
                  height: crop.height / 2,
                  child: PdfAnnotationOverlay(
                    adapter: adapter,
                    pageIndex: 0,
                    onSelected: () {},
                    onChanged: () => commits++,
                  ),
                ),
              ),
            ),
          ),
        );
        final outline = find.byKey(const ValueKey('pdf-selection-outline'));
        expect(outline, findsOneWidget);
        final initial = tester.getRect(outline);
        final first = await tester.startGesture(
          initial.center - const Offset(20, 0),
          pointer: 1,
        );
        await first.moveBy(const Offset(25, 0));
        await tester.pump();
        await first.moveBy(const Offset(10, 0));
        await tester.pump();
        final second = await tester.startGesture(
          initial.center + const Offset(35, 0),
          pointer: 2,
        );
        await tester.pump();
        await second.moveBy(const Offset(20, 0));
        await first.moveBy(const Offset(-15, 0));
        await tester.pump();
        await second.moveBy(const Offset(15, 0));
        await tester.pump();
        expect(tester.getRect(outline).width, greaterThan(initial.width));
        expect(commits, 0);
        await second.up();
        await tester.pump();
        expect(
          commits,
          0,
          reason: 'Lifting one finger must not commit or reload',
        );
        if (moveAfterPinch) await first.moveBy(const Offset(0, 20));
        await first.up();
        await tester.pump();
        expect(commits, 1);
        final transformed = adapter.selectedAnnotationRect!;
        expect(transformed.width, greaterThan(200));
        expect(transformed.width / transformed.height, closeTo(1, .01));
        expect(adapter.selectedAnnotationIndex, 0);
        adapter.undo();
        final restored = PdfDocument.open(
          adapter.bytes,
        ).page(0).annotations.single.rect;
        expect(restored.left, closeTo(100, .01));
        expect(restored.width, closeTo(200, .01));
        adapter.redo();
        adapter.deleteSelected();
        expect(adapter.hasAnnotations, isFalse);
        adapter.undo();
        expect(adapter.hasAnnotations, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'empty-space drag reaches viewer; tap clears selection; tap reselects',
    (tester) async {
      final adapter = await fixture();
      adapter.addFreeText('Select me', rect: const PdfRect(100, 400, 300, 600));
      final crop = adapter.pageCropBox();
      var pageDrags = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: GestureDetector(
                // Match pdfrx's InteractiveViewer hit-testing behavior.
                behavior: HitTestBehavior.opaque,
                onScaleUpdate: (_) => pageDrags++,
                child: SizedBox(
                  width: crop.width / 2,
                  height: crop.height / 2,
                  child: PdfAnnotationOverlay(
                    adapter: adapter,
                    pageIndex: 0,
                    onSelected: () {},
                    onChanged: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final pan = await tester.startGesture(const Offset(240, 330));
      await pan.moveBy(const Offset(0, -40));
      await pan.moveBy(const Offset(0, -20));
      await pan.up();
      expect(pageDrags, greaterThan(0));
      await tester.tapAt(const Offset(240, 330));
      await tester.pumpAndSettle();
      expect(adapter.selectedAnnotation, isNull);
      expect(find.byKey(const ValueKey('pdf-selection-outline')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('pdf-annotation-0')));
      await tester.pumpAndSettle();
      expect(adapter.selectedAnnotationIndex, 0);
      expect(
        find.byKey(const ValueKey('pdf-selection-outline')),
        findsOneWidget,
      );
    },
  );
}

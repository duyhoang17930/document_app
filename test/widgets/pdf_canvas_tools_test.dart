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

  Future<void> show(
    WidgetTester tester,
    PdfEditingMutationAdapter adapter,
    PdfCanvasTool tool, {
    VoidCallback? changed,
    void Function(int, Offset)? note,
    void Function(int, PdfRect)? area,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 300,
              height: 400,
              child: PdfAnnotationOverlay(
                adapter: adapter,
                pageIndex: 0,
                tool: tool,
                onSelected: () {},
                onChanged: changed ?? () {},
                onNoteRequested: note,
                onAreaSelected: area,
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('Draw immediately writes page-space ink, undo removes a stroke', (
    tester,
  ) async {
    final adapter = await fixture();
    adapter.setColor(Colors.blue);
    adapter.setStrokeWidth(5);
    var changed = 0;
    await show(tester, adapter, PdfCanvasTool.draw, changed: () => changed++);
    final stroke = await tester.startGesture(const Offset(40, 80));
    await stroke.moveBy(const Offset(40, 20));
    await tester.pumpAndSettle();
    await stroke.moveBy(const Offset(30, -10));
    await stroke.up();
    await tester.pumpAndSettle();
    expect(changed, 1);
    final annotation = PdfDocument.open(
      adapter.bytes,
    ).page(0).annotations.single;
    expect(annotation.subtype, 'Ink');
    final points = annotation.inkList!.single;
    final expected = pdfPlacementPoint(
      const Offset(40, 80),
      const Size(300, 400),
      adapter.pageCropBox(),
      0,
    );
    expect(points.first.$1, closeTo(expected.dx, .01));
    expect(points.first.$2, closeTo(expected.dy, .01));
    expect(points.length, greaterThan(1));
    adapter.undo();
    expect(adapter.hasAnnotations, isFalse);
    adapter.redo();
    expect(adapter.hasAnnotations, isTrue);
  });

  testWidgets(
    'Note sends tapped PDF position and existing items stay selectable',
    (tester) async {
      final adapter = await fixture();
      Offset? position;
      await show(
        tester,
        adapter,
        PdfCanvasTool.note,
        note: (page, point) {
          expect(page, 0);
          position = point;
        },
      );
      await tester.tapAt(const Offset(60, 100));
      await tester.pumpAndSettle();
      final expected = pdfPlacementPoint(
        const Offset(60, 100),
        const Size(300, 400),
        adapter.pageCropBox(),
        0,
      );
      expect(position, expected);
      expect(
        adapter.hasAnnotations,
        isFalse,
        reason: 'A canceled note dialog must not insert a note',
      );
      adapter.addNote(
        'Note',
        rect: PdfRect(
          expected.dx,
          expected.dy - 20,
          expected.dx + 20,
          expected.dy,
        ),
      );
      adapter.clearSelection();
      await show(
        tester,
        adapter,
        PdfCanvasTool.note,
        note: (_, _) => fail('Existing item should select'),
      );
      await tester.tap(find.byKey(const ValueKey('pdf-annotation-0')));
      await tester.pumpAndSettle();
      expect(adapter.selectedAnnotationIndex, 0);
    },
  );

  testWidgets('Compose area drag creates a redaction even over an annotation', (
    tester,
  ) async {
    final adapter = await fixture();
    adapter.addFreeText('Existing', rect: const PdfRect(50, 500, 250, 700));
    PdfRect? result;
    await show(
      tester,
      adapter,
      PdfCanvasTool.area,
      area: (page, rect) {
        result = rect;
        adapter.addRedaction(pageIndex: page, rect: rect);
      },
    );
    final item = find.byKey(const ValueKey('pdf-annotation-0'));
    final start = tester.getCenter(item);
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(60, 40));
    await gesture.moveBy(const Offset(20, 10));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(adapter.hasRedactions, isTrue);
    expect(
      PdfDocument.open(adapter.bytes).page(0).annotations.first.rect.left,
      50,
    );
    adapter.undo();
    expect(adapter.hasRedactions, isFalse);
  });

  testWidgets('switching out of Draw cancels unfinished ink', (tester) async {
    final adapter = await fixture();
    await show(tester, adapter, PdfCanvasTool.draw);
    final gesture = await tester.startGesture(const Offset(40, 80));
    await gesture.moveBy(const Offset(40, 20));
    await show(tester, adapter, PdfCanvasTool.note);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(adapter.hasAnnotations, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('holding before an area drag still creates the mark', (
    tester,
  ) async {
    final adapter = await fixture();
    var marks = 0;
    await show(tester, adapter, PdfCanvasTool.area, area: (_, _) => marks++);
    final gesture = await tester.startGesture(const Offset(40, 80));
    await tester.pump(const Duration(seconds: 1));
    await gesture.moveBy(const Offset(80, 40));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(marks, 1);
  });
}

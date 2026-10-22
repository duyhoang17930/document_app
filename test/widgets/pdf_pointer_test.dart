import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/engines/pdf/src/pdf_placement_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_document/pdf_document.dart';

void main() {
  testWidgets('drag moves an inserted item, tap erases it, undo restores it', (
    tester,
  ) async {
    final pdf = pw.Document()..addPage(pw.Page(build: (_) => pw.Text('Page')));
    final adapter = PdfEditingMutationAdapter(await pdf.save());
    adapter.addFreeText('Move me', rect: const PdfRect(100, 100, 200, 200));
    final crop = adapter.pageCropBox();
    var changes = 0;
    Future<void> show(PdfPointerMode mode) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: crop.width / 2,
              height: crop.height / 2,
              child: PdfPlacementOverlay(
                adapter: adapter,
                pageIndex: 0,
                mode: mode,
                onSelected: () {},
                onChanged: () => changes++,
              ),
            ),
          ),
        ),
      ),
    );
    await show(PdfPointerMode.move);
    final origin = tester.getTopLeft(find.byType(PdfPlacementOverlay));
    final start = origin + Offset(75, (crop.top - 150) / 2);
    // Start at the item center and move 40 PDF points right, 20 down.
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(20, 10));
    await gesture.up();
    await tester.pump();
    expect(changes, 1);
    expect(adapter.selectedAnnotationRect!.left, closeTo(140, 1));
    expect(adapter.selectedAnnotationRect!.bottom, closeTo(80, 1));
    await show(PdfPointerMode.erase);
    await tester.tapAt(start + const Offset(20, 10));
    expect(adapter.hasAnnotations, isFalse);
    expect(changes, 2);
    adapter.undo();
    expect(adapter.hasAnnotations, isTrue);
    adapter.undo();
    expect(
      PdfDocument.open(adapter.bytes).page(0).annotations.single.rect.left,
      100,
    );
  });
}

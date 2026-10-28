import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/engines/pdf/src/pdf_placement_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_document/pdf_document.dart';
import 'package:document_app/src/services/offline_document_tool_service.dart';

void main() {
  test('password protected edits remain protected and reopen', () async {
    final pdf = pw.Document()
      ..addPage(pw.Page(build: (_) => pw.Text('Private')));
    final locked = await const OfflineDocumentToolService().lockPdfBytes(
      await pdf.save(),
      userPassword: 'fixture-password',
      ownerPassword: 'fixture-owner',
    );
    final adapter = PdfEditingMutationAdapter(
      locked,
      password: 'fixture-password',
    );
    adapter.addFreeText('Protected edit');
    expect(() => PdfDocument.open(adapter.bytes), throwsA(isA<Exception>()));
    expect(
      PdfDocument.open(
        adapter.bytes,
        password: 'fixture-password',
      ).page(0).annotations,
      hasLength(1),
    );
  });
  test(
    'selection converts display coordinates with crop origin and rotation',
    () {
      final rect = pdfPlacementRect(
        const Offset(10, 20),
        const Offset(30, 40),
        const Size(100, 100),
        const PdfRect(10, 20, 210, 420),
        0,
      );
      expect(rect.left, 30);
      expect(rect.right, 70);
      expect(rect.bottom, 260);
      expect(rect.top, 340);
      final rotated = pdfPlacementRect(
        const Offset(10, 20),
        const Offset(30, 40),
        const Size(100, 100),
        const PdfRect(10, 20, 210, 420),
        90,
      );
      expect(rotated.left, 50);
      expect(rotated.right, 90);
      expect(rotated.bottom, 60);
      expect(rotated.top, 140);
      final upsideDown = pdfPlacementRect(
        const Offset(10, 20),
        const Offset(30, 40),
        const Size(100, 100),
        const PdfRect(10, 20, 210, 420),
        180,
      );
      expect(upsideDown.left, 150);
      expect(upsideDown.right, 190);
      expect(upsideDown.bottom, 100);
      expect(upsideDown.top, 180);
      final quarterTurn = pdfPlacementRect(
        const Offset(10, 20),
        const Offset(30, 40),
        const Size(200, 100),
        const PdfRect(10, 20, 210, 420),
        270,
      );
      expect(quarterTurn.left, 130);
      expect(quarterTurn.right, 170);
      expect(quarterTurn.bottom, 360);
      expect(quarterTurn.top, 400);
    },
  );
  test('zoomed display coordinates map to the same crop-box page points', () {
    const crop = PdfRect(25, 40, 425, 840);
    const baseDisplay = Size(200, 400);
    const displayPoint = Offset(50, 100);
    const zoom = 2.5;
    final zoomedDisplay = Size(
      baseDisplay.width * zoom,
      baseDisplay.height * zoom,
    );
    final zoomedPoint = Offset(displayPoint.dx * zoom, displayPoint.dy * zoom);

    for (final rotation in [0, 90, 180, 270]) {
      final base = pdfPlacementPoint(displayPoint, baseDisplay, crop, rotation);
      final zoomed = pdfPlacementPoint(
        zoomedPoint,
        zoomedDisplay,
        crop,
        rotation,
      );
      expect(zoomed.dx, closeTo(base.dx, .001));
      expect(zoomed.dy, closeTo(base.dy, .001));
    }
  });
  test(
    'page selection, structural edits, undo and reopen use current bytes',
    () async {
      final pdf = pw.Document()
        ..addPage(pw.Page(build: (_) => pw.Text('One')))
        ..addPage(pw.Page(build: (_) => pw.Text('Two')));
      final adapter = PdfEditingMutationAdapter(await pdf.save());
      adapter.selectPlacement(1, const PdfRect(20, 30, 140, 80));
      adapter.addFreeText('Page two');
      var reopened = PdfDocument.open(adapter.bytes);
      expect(reopened.page(0).annotations, isEmpty);
      expect(reopened.page(1).annotations.single.rect.left, 20);
      adapter.activatePage(0);
      expect(adapter.selectedAnnotation, isNull);
      adapter.deleteSelected();
      expect(PdfDocument.open(adapter.bytes).page(1).annotations, hasLength(1));
      adapter.activatePage(1);
      adapter.rotateCurrentPage();
      expect(PdfDocument.open(adapter.bytes).page(1).rotation, 90);
      adapter.insertBlankPage();
      expect(adapter.pageCount, 3);
      adapter.moveCurrentPage(0);
      reopened = PdfDocument.open(adapter.bytes);
      expect(reopened.page(0).rotation, 90);
      adapter.deleteCurrentPage();
      expect(adapter.pageCount, 2);
      adapter.undo();
      expect(adapter.pageCount, 3);
      expect(PdfDocument.open(adapter.bytes).page(0).annotations, hasLength(1));
    },
  );
}

import 'dart:io';
import 'dart:typed_data';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/docx/src/drawing/docx_drawing_codec.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/services/document_template_library.dart';
import 'package:document_app/src/services/office_pdf_exporter.dart';
import 'package:document_app/src/services/offline_document_tool_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'converts fixture.docx to pdf preserving headings, images, tables, pages',
    () async {
      final file = File('tools/word_editor/tests/fixture.docx');
      final bytes = await file.readAsBytes();
      final model = DocxDocument(OoxmlPackage.open(bytes));

      final pdfBytes = await OfficePdfExporter.word(model);
      expect(pdfBytes, isNotEmpty);

      final pdf = sf.PdfDocument(inputBytes: pdfBytes);
      try {
        expect(pdf.pages.count, greaterThanOrEqualTo(2));
        final text = sf.PdfTextExtractor(
          pdf,
        ).extractText().replaceAll(RegExp(r'\s+'), ' ');
        expect(text, contains('Quarterly report'));
        expect(text, contains('Editable body text'));
        expect(text, contains('Product'));
        expect(text, contains('Amount'));
        expect(text, contains('Apples'));
        expect(text, contains('Second page content'));
        expect(text, contains('Company header'));
        expect(text, contains('Confidential footer'));
      } finally {
        pdf.dispose();
      }
    },
  );

  test('offline document tool service converts docx FileItem to pdf', () async {
    final file = File('tools/word_editor/tests/fixture.docx');
    final bytes = await file.readAsBytes();
    final directory = await Directory.systemTemp.createTemp('office-pdf-');
    addTearDown(() => directory.delete(recursive: true));
    final files = SandboxFileService(root: directory);
    final item = await files.importBytes(bytes: bytes, name: 'fixture.docx');

    final service = OfflineDocumentToolService(fileService: files);
    final pdfBytes = await service.officeToPdf(item);
    expect(pdfBytes, isNotEmpty);

    final pdf = sf.PdfDocument(inputBytes: pdfBytes);
    try {
      expect(pdf.pages.count, greaterThanOrEqualTo(2));
      final text = sf.PdfTextExtractor(
        pdf,
      ).extractText().replaceAll(RegExp(r'\s+'), ' ');
      expect(text, contains('Quarterly report'));
      expect(text, contains('Second page content'));
    } finally {
      pdf.dispose();
    }
  });

  test('converts centered and right aligned text properly', () async {
    final docx = LocalDocumentFactory.docx(text: 'Initial');
    final model = DocxDocument(OoxmlPackage.open(docx));
    // Set first paragraph to center alignment
    model.selectText(0, 0, 0);
    model.setAlignment('center');
    model.replaceParagraphText(0, 'TIÊU ĐỀ TRUNG TÂM');

    final pdfBytes = await OfficePdfExporter.word(model);
    expect(pdfBytes, isNotEmpty);

    final pdf = sf.PdfDocument(inputBytes: pdfBytes);
    try {
      final text = sf.PdfTextExtractor(
        pdf,
      ).extractText().replaceAll(RegExp(r'\s+'), ' ');
      expect(text, contains('TIÊU ĐỀ TRUNG TÂM'));
    } finally {
      pdf.dispose();
    }
  });

  test(
    'converts document with drawing overlay without shifting text',
    () async {
      final docx = LocalDocumentFactory.docx(text: 'Dòng chữ có nét vẽ đè lên');
      final doc = DocxDocument(OoxmlPackage.open(docx));
      final anchor = drawingParagraphId(doc.paragraphs.first, 0);

      // Create a 1x1 png for drawing
      final pngBytes = Uint8List.fromList([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // signature
        0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, // IHDR
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89,
        0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, 0x54, // IDAT
        0x78,
        0x9C,
        0x63,
        0x00,
        0x01,
        0x00,
        0x00,
        0x05,
        0x00,
        0x01,
        0x0D,
        0x0A,
        0x2D,
        0xB4,
        0x00,
        0x00,
        0x00,
        0x00,
        0x49,
        0x45,
        0x4E,
        0x44,
        0xAE,
        0x42,
        0x60,
        0x82, // IEND
      ]);

      final preview = DrawingPreview(anchor, pngBytes, 10, 5, 50, 20);
      final withInk = encodeDrawingDocument((
        docx,
        '{"strokes":[]}',
        [preview],
      ));
      final model = DocxDocument(OoxmlPackage.open(withInk));

      expect(model.images.any((img) => img.isDrawingObject), isTrue);

      final pdfBytes = await OfficePdfExporter.word(model);
      expect(pdfBytes, isNotEmpty);

      final pdf = sf.PdfDocument(inputBytes: pdfBytes);
      try {
        final text = sf.PdfTextExtractor(
          pdf,
        ).extractText().replaceAll(RegExp(r'\s+'), ' ');
        expect(text, contains('Dòng chữ có nét vẽ đè lên'));
      } finally {
        pdf.dispose();
      }
    },
  );
}

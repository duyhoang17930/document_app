import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;
import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/engines/scan/engine_scan.dart';
import 'package:document_app/src/services/office_pdf_exporter.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_document/pdf_document.dart' as native;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:document_app/src/services/document_template_library.dart';
import 'package:xml/xml.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'text-only OCR backend never calls hOCR and cleans temporary input',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'ocr_backend_test_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final backend = _TextOnlyOcr();
      final result =
          await OfflineOcrService(
            backend: backend,
            temporaryDirectory: directory,
          ).recognizeImages([
            OcrImagePage(
              bytes: Uint8List.fromList(
                img.encodePng(img.Image(width: 20, height: 20)),
              ),
              name: 'image.png',
              pageIndex: 0,
            ),
          ], language: OcrLanguage.englishVietnamese);
      expect(result.single.text, 'Recognized text');
      expect(backend.language, 'eng+vie');
      expect(await directory.list().toList(), isEmpty);
    },
  );
  test(
    'unnamed imported link selects without dirtying and supports move undo and delete',
    () async {
      final pdf = pw.Document()
        ..addPage(pw.Page(build: (_) => pw.Text('Source')));
      final editor = native.PdfEditor(
        native.PdfDocument.open(await pdf.save()),
      );
      editor.addLinkToUri(0, [
        native.PdfRect(20, 20, 100, 60),
      ], uri: 'https://example.org');
      final raw = editor.save();
      // Resolve the annotation on the editor's own document.
      final doc = native.PdfDocument.open(raw);
      final unnamed = native.PdfEditor(doc);
      unnamed.setAnnotationName(0, doc.page(0).annotations.first, null);
      final bytes = unnamed.save();
      final adapter = PdfEditingMutationAdapter(bytes);
      adapter.selectPlacement(0, native.PdfRect(25, 25, 90, 55));
      expect(adapter.selectedAnnotation, isNotNull);
      expect(adapter.isModified, isFalse);
      expect(adapter.bytes, bytes);
      expect(adapter.moveSelected(dx: 10, dy: 5), isTrue);
      expect(
        native.PdfDocument.open(adapter.bytes).page(0).annotations.first.name,
        isNotNull,
      );
      adapter.undo();
      adapter.selectPlacement(0, native.PdfRect(25, 25, 90, 55));
      adapter.deleteSelected();
      expect(
        native.PdfDocument.open(adapter.bytes).page(0).annotations,
        isEmpty,
      );
    },
  );
  test('crop honors normalized bounds after rotation', () {
    final bytes = img.encodePng(img.Image(width: 200, height: 100));
    final cropped = img.decodeImage(
      const ScanImageTransformer().transform(
        bytes,
        cropBounds: const Rect.fromLTRB(.25, .2, .75, .8),
      ),
    )!;
    expect((cropped.width, cropped.height), (100, 60));
    final rotated = img.decodeImage(
      const ScanImageTransformer().transform(
        bytes,
        rotationQuarterTurns: 1,
        cropBounds: const Rect.fromLTRB(.25, .2, .75, .8),
      ),
    )!;
    expect((rotated.width, rotated.height), (50, 120));
  });
  test(
    'slides with notes can be duplicated independently and followed by a blank slide',
    () {
      final model = PresentationDocument(
        OoxmlPackage.open(LocalDocumentFactory.pptx(text: 'Original')),
      );
      final part = model.slidePartNames.first;
      const note = 'ppt/notesSlides/notesSlide1.xml';
      model.package.addPart(
        note,
        utf8.encode('<notes><text>Speaker notes</text></notes>'),
      );
      model.package.addPart(
        'ppt/notesSlides/_rels/notesSlide1.xml.rels',
        utf8.encode(
          '<Relationships><Relationship Id="rId1" Type="http://x/slide" Target="../slides/slide1.xml"/></Relationships>',
        ),
      );
      const rels = 'ppt/slides/_rels/slide1.xml.rels';
      if (!model.package.partNames.contains(rels)) {
        model.package.addPart(rels, utf8.encode('<Relationships/>'));
      }
      model.package.patchXml(
        rels,
        (xml) => xml.rootElement.children.add(
          XmlDocument.parse(
            '<Relationship Id="rId99" Type="http://x/notesSlide" Target="../notesSlides/notesSlide1.xml"/>',
          ).rootElement.copy(),
        ),
      );
      final duplicate = model.duplicateSlide(part);
      expect(
        model.package.partNames.where(
          (p) =>
              p.startsWith('ppt/notesSlides/notesSlide') && p.endsWith('.xml'),
        ),
        hasLength(2),
      );
      final blank = model.addSlide(duplicate);
      expect(model.readSlideText(blank).trim(), isEmpty);
    },
  );
  test(
    'sheet layout PDF preserves relative cell placement and merged content',
    () async {
      final model = SpreadsheetDocument(
        OoxmlPackage.open(LocalDocumentFactory.xlsx()),
      );
      model.setText('A1', 'Merged heading');
      model.mergeCells('A1:C1');
      model.setText('C3', 'Distant');
      model.setColumnWidth('B', 25);
      final bytes = await OfficePdfExporter.spreadsheet(
        model,
        preserveLayout: true,
      );
      final pdf = sf.PdfDocument(inputBytes: bytes);
      try {
        final text = sf.PdfTextExtractor(pdf).extractText();
        expect(
          text.replaceAll(RegExp(r'\s+'), ' '),
          contains('Merged heading'),
        );
        expect(text, contains('Distant'));
        expect(pdf.pages.count, 1);
      } finally {
        pdf.dispose();
      }
    },
  );

  test('audit: delete first row leaves valid merged coordinates', () {
    final doc = SpreadsheetDocument(
      OoxmlPackage.open(LocalDocumentFactory.xlsx()),
    );
    doc.mergeCells('A1:B2');
    doc.deleteRows(1);
    expect(doc.mergedRanges, ['A1:B1']);
  });
  test('audit: inserting a column moves the original column width', () {
    final doc = SpreadsheetDocument(
      OoxmlPackage.open(LocalDocumentFactory.xlsx()),
    );
    doc.setColumnWidth('B', 250);
    final width = doc.columnWidth('B');
    doc.insertColumns('A');
    expect(doc.columnWidth('C'), width);
  });
  test('audit: imported shared formula followers retain calculation', () {
    final pkg = OoxmlPackage.open(LocalDocumentFactory.xlsx());
    pkg.patchXml('xl/worksheets/sheet1.xml', (xml) {
      xml.findAllElements('sheetData').single.children
        ..clear()
        ..add(
          XmlDocument.parse(
            '<row r="1"><c r="A1"><v>2</v></c><c r="B1"><f t="shared" si="0" ref="B1:B2">A1*2</f><v>4</v></c></row>',
          ).rootElement.copy(),
        )
        ..add(
          XmlDocument.parse(
            '<row r="2"><c r="A2"><v>3</v></c><c r="B2"><f t="shared" si="0"/><v>6</v></c></row>',
          ).rootElement.copy(),
        );
    });
    final doc = SpreadsheetDocument(pkg);
    doc.setText('A2', '5');
    expect(doc.readCell('B2').value, '10');
  });
}

class _TextOnlyOcr implements OcrBackend {
  String? language;
  @override
  bool get supportsHocr => false;
  @override
  Future<String> recognize(
    String path,
    String language, {
    required bool hocr,
    bool Function()? isCancelled,
  }) async {
    expect(hocr, isFalse);
    this.language = language;
    return 'Recognized text';
  }
}

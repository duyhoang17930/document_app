import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'dart:io';
import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/src/services/document_template_library.dart';
import 'package:document_app/src/services/office_pdf_exporter.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as pdf;

SpreadsheetDocument fresh() =>
    SpreadsheetDocument(OoxmlPackage.open(LocalDocumentFactory.xlsx()));
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'renaming then importing the old filename keeps separate identities',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'document_identity_test_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final service = SandboxFileService(root: directory);
      final original = await service.importBytes(bytes: [1], name: 'A.pdf');
      final renamed = await service.rename(original, 'B.pdf');
      final imported = await service.importBytes(bytes: [2], name: 'A.pdf');
      expect(renamed.id, original.id);
      expect(imported.id, isNot(renamed.id));
      expect(await service.read(renamed), [1]);
    },
  );
  test('replacing formulas and editing inputs updates dependent caches', () {
    final d = fresh();
    d.setText('A1', '2');
    d.setFormula('B1', '=A1+1');
    d.setFormula('B1', '=A1+2');
    expect(d.readCell('B1').value, '4');
    d.setText('A1', '10');
    expect(d.readCell('B1').value, '12');
    final reopened = SpreadsheetDocument(OoxmlPackage.open(d.snapshot()));
    expect(reopened.readCell('B1').formula, 'A1+2');
    expect(reopened.readCell('B1').value, '12');
  });
  test('numeric edit paste and fill retain numeric cell types', () {
    final d = fresh();
    d.setText('A1', '123');
    d.pasteTsv('B1', '456');
    d.fillDown('A1:A2');
    for (final address in ['A1', 'B1', 'A2']) {
      final cell = d.package
          .readXml(d.sheetPart)
          .findAllElements('c')
          .firstWhere((e) => e.getAttribute('r') == address);
      expect(cell.getAttribute('t'), isNot('inlineStr'));
    }
  });
  test('structural edits respect boundaries absolute refs and ranges', () {
    final d = fresh();
    d.setFormula('B1', '=A1+1');
    d.insertRows(5);
    expect(d.readCell('B1').formula, 'A1+1');
    d.setFormula('C1', r'=$A$5');
    d.insertRows(3);
    expect(d.readCell('C1').formula, r'$A$6');
    d.setFormula('B8', '=SUM(A1:A5)');
    d.deleteRows(1);
    expect(d.readCell('B7').formula, 'SUM(A1:A4)');
  });
  test('cross-sheet ranges and renames preserve references', () {
    final d = fresh();
    final first = d.sheetPart;
    d.setText('A1', '2');
    final second = d.addSheet(name: 'Totals');
    d.setFormula('B1', "=SUM('Sheet 1'!A1:A5)");
    d.selectSheet(first);
    d.insertRows(1);
    d.selectSheet(second);
    expect(d.readCell('B1').formula, "SUM('Sheet 1'!A2:A6)");
    d.renameSheet(first, 'Renamed');
    expect(d.readCell('B1').formula, "SUM('Renamed'!A2:A6)");
    expect(d.readCell('B1').value, '2');
  });
  test('formats filters and merged ranges survive reopening', () {
    final d = fresh();
    d.setText('A1', 'Amount');
    d.setText('A2', '12');
    d.setText('A3', '24');
    d.setCellStyle('A2', const SpreadsheetCellStyle(numberFormat: 'currency'));
    d.setAutoFilter('A1:A3');
    d.setFilterValues(0, {'12'});
    d.mergeCells('B2:C3');
    d.setFreezePanes(rows: 1, columns: 1);
    final reopened = SpreadsheetDocument(OoxmlPackage.open(d.snapshot()));
    expect(reopened.displayValue('A2'), r'$12.00');
    expect(reopened.rowMatchesFilters(2), isTrue);
    expect(reopened.rowMatchesFilters(3), isFalse);
    expect(reopened.mergedRanges, ['B2:C3']);
    expect(reopened.frozenPanes, (rows: 1, columns: 1));
  });
  test('unsupported imported filters do not hide every data row', () {
    final d = fresh();
    d.setText('A1', 'Header');
    d.setText('A2', '12');
    d.setAutoFilter('A1:A2');
    d.package.patchXml(d.sheetPart, (xml) {
      xml
          .findAllElements('autoFilter')
          .single
          .children
          .add(
            XmlElement(
              XmlName('filterColumn'),
              [XmlAttribute(XmlName('colId'), '0')],
              [XmlElement(XmlName('customFilters'))],
            ),
          );
    });
    expect(d.rowMatchesFilters(2), isTrue);
  });

  test(
    'slide preview includes every image and PDF retains source aspect',
    () async {
      final d = PresentationDocument(
        OoxmlPackage.open(LocalDocumentFactory.pptx(text: 'Slide content')),
      );
      final part = d.slidePartNames.first;
      d.package.patchXml('ppt/presentation.xml', (xml) {
        final size = xml.descendants.whereType<XmlElement>().firstWhere(
          (e) => e.name.local == 'sldSz',
        );
        size.setAttribute('cx', '9144000');
        size.setAttribute('cy', '6858000');
      });
      final png = Uint8List.fromList(
        img.encodePng(img.Image(width: 2, height: 2)),
      );
      for (var i = 0; i < 4; i++) {
        d.insertImage(part, png, extension: 'png');
      }
      d.insertShape(part, 'Circle');
      expect(d.visualObjects(part).where((o) => o.image != null), hasLength(4));
      expect(d.visualObjects(part).last.preset, 'ellipse');
      final bytes = await OfficePdfExporter.presentation(d);
      final result = pdf.PdfDocument(inputBytes: bytes);
      try {
        expect(
          result.pages[0].size.width / result.pages[0].size.height,
          closeTo(4 / 3, .01),
        );
        expect(
          pdf.PdfTextExtractor(
            result,
          ).extractText().replaceAll(RegExp(r'\s+'), ' '),
          contains('Slide content'),
        );
      } finally {
        result.dispose();
      }
    },
  );

  test('long spreadsheet cell text exports across continuation rows', () async {
    final d = fresh();
    d.setText('A1', List.filled(100, 'Long cell line').join('\n'));
    final result = pdf.PdfDocument(
      inputBytes: await OfficePdfExporter.spreadsheet(d),
    );
    try {
      expect(result.pages.count, greaterThan(1));
      expect(result.pages.count, lessThan(30));
    } finally {
      result.dispose();
    }
  });

  test('PowerPoint edits preserve paragraphs and unchanged styled runs', () {
    final archive = Archive()
      ..addFile(
        ArchiveFile.bytes(
          'ppt/slides/slide1.xml',
          utf8.encode(
            '<p:sld xmlns:p="urn:p" xmlns:a="urn:a"><p:cSld><p:spTree><p:sp><p:nvSpPr><p:cNvPr id="1"/></p:nvSpPr><p:txBody><a:bodyPr/><a:p><a:r><a:rPr b="1"/><a:t>Hello </a:t></a:r><a:r><a:rPr i="1"/><a:t>world</a:t></a:r></a:p><a:p><a:pPr/><a:r><a:t>Second</a:t></a:r></a:p></p:txBody></p:sp></p:spTree></p:cSld></p:sld>',
          ),
        ),
      );
    final d = PresentationDocument(
      OoxmlPackage.open(ZipEncoder().encode(archive)),
    );
    final part = d.slidePartNames.first;
    expect(d.editableText(part), 'Hello world\nSecond');
    d.replaceSlideText(part, 'Hello beautiful world\nSecond');
    final nodes = d.package
        .readXml(part)
        .descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 't')
        .toList();
    expect(nodes.map((e) => e.innerText), [
      'Hello beautiful ',
      'world',
      'Second',
    ]);
    expect(d.editableText(part), 'Hello beautiful world\nSecond');
    d.insertShape(part, 'Text box');
    expect(d.visualObjects(part).length, 2);
  });
  test('spreadsheet PDF includes distant cells and other sheets', () async {
    final d = fresh();
    d.setText('M51', 'BeyondOldLimit');
    d.addSheet(name: 'Other');
    d.setText('Z120', 'SecondSheetContent');
    final bytes = await OfficePdfExporter.spreadsheet(d);
    final document = pdf.PdfDocument(inputBytes: bytes);
    try {
      final text = pdf.PdfTextExtractor(document).extractText();
      expect(text, contains('BeyondOldLimit'));
      expect(text, contains('SecondSheetContent'));
      expect(document.pages.count, greaterThanOrEqualTo(2));
    } finally {
      document.dispose();
    }
  });
}

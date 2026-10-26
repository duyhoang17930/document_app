import 'dart:typed_data';

import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/engines/docx/src/word_image_data.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:xml/xml.dart';

Uint8List png(int red) => Uint8List.fromList(
  image.encodePng(
    image.Image(width: 8, height: 4)..setPixelRgb(0, 0, red, 0, 0),
  ),
);
DocxDocument document() => DocxDocument(
  OoxmlPackage.open(LocalDocumentFactory.docx(text: 'Before after')),
);
DocxDocument reopen(DocxDocument doc) {
  final bytes = doc.package.encode();
  validateDocxBytes(bytes);
  return DocxDocument(OoxmlPackage.open(bytes));
}

List<XmlElement> tables(DocxDocument doc) =>
    doc.xml.findAllElements('w:tbl').toList();
void selectCell(DocxDocument doc, int index) => doc.selectText(index + 1, 0, 0);

void main() {
  test(
    'strict Word image insertion retains strict drawing and relationship namespaces',
    () {
      final doc = document();
      doc.restoreXml(
        '<w:document xmlns:w="http://purl.oclc.org/ooxml/wordprocessingml/main"><w:body><w:p><w:r><w:t>Strict</w:t></w:r></w:p></w:body></w:document>',
      );
      doc.selectText(0, 6, 6);
      doc.insertImage(png(255), 80, 40);
      doc.resizeSelectedImage(160, 80);
      doc.replaceSelectedImage(png(100));
      expect(reopen(doc).images.single.bytes, png(100));
      expect(
        doc.xml.descendants
            .whereType<XmlElement>()
            .firstWhere((n) => n.name.local == 'blip')
            .namespaceUri,
        'http://purl.oclc.org/ooxml/drawingml/main',
      );
      expect(
        doc.package
            .readXml('word/_rels/document.xml.rels')
            .rootElement
            .childElements
            .last
            .getAttribute('Type'),
        'http://purl.oclc.org/ooxml/officeDocument/relationships/image',
      );
    },
  );
  test(
    'default Word namespace and detached row copies retain bindings and content',
    () {
      final doc = document();
      doc.restoreXml(
        '<document xmlns="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><body><p><r><t>Original</t></r></p></body></document>',
      );
      doc.insertTable(2, 2);
      doc.replaceParagraphText(1, 'Only once');
      doc.tableAction('addRowBefore');
      expect(reopen(doc).plainText.split('Only once'), hasLength(2));
      selectCell(doc, 0);
      doc.tableAction('addColumnAfter');
      expect(tables(reopen(doc)).single.findAllElements('w:tc'), hasLength(9));
      expect(reopen(doc).plainText, startsWith('Original'));
      doc.tableAction('deleteTable');
      expect(reopen(doc).paragraphs, hasLength(2));
    },
  );
  test(
    'insert image at caret, resize and replace without overwriting source media',
    () {
      final doc = document()..selectText(0, 7, 7);
      doc.insertImage(png(255), 80, 40, alt: 'A & B');
      final runs = doc.paragraphs.first.childElements
          .where((e) => DocxDocument.isWordElement(e, 'r'))
          .toList();
      expect(runs.map((e) => e.name.local), ['r', 'r', 'r']);
      expect(runs.elementAt(1).findAllElements('w:drawing'), hasLength(1));
      final first = reopen(doc).images.single;
      expect(first.alt, 'A & B');
      expect(first.bytes, png(255));
      expect(doc.plainText, 'Before after');
      final before = doc.package.snapshot();
      doc.resizeSelectedImage(160, 80);
      final resized = reopen(doc);
      expect(resized.images.single.width, 160);
      final drawingExtent = resized.xml.descendants
          .whereType<XmlElement>()
          .firstWhere(
            (node) =>
                node.name.local == 'ext' &&
                node.namespaceUri?.contains('drawingml') == true &&
                node.parentElement?.name.local == 'xfrm',
          );
      expect(drawingExtent.getAttribute('cx'), '1524000');
      expect(drawingExtent.getAttribute('cy'), '762000');
      doc.replaceSelectedImage(png(100));
      expect(reopen(doc).images.single.bytes, png(100));
      expect(doc.package.partBytes('word/media/document-app-1.png'), png(255));
      doc.package.restore(before);
      expect(reopen(doc).images.single.bytes, png(255));
      expect(reopen(doc).images.single.width, 80);
      expect(
        doc.package.partNames.where((p) => p.endsWith('.png')),
        hasLength(1),
      );
    },
  );

  test(
    'resource IDs and filenames avoid collisions; shared image stays unchanged',
    () {
      final doc = document();
      doc.insertImage(png(255), 80, 40);
      doc.insertImage(png(100), 80, 40);
      expect(doc.images.map((e) => e.id).toSet(), hasLength(2));
      doc.selectedImageId = doc.images.first.id;
      doc.replaceSelectedImage(png(50));
      expect(reopen(doc).images.map((e) => e.bytes), [png(50), png(100)]);
    },
  );

  test(
    'image preparation normalizes JPEG and rejects corrupt/oversized input',
    () {
      final jpeg = Uint8List.fromList(
        image.encodeJpg(image.Image(width: 800, height: 400)),
      );
      final prepared = prepareWordImage(jpeg);
      expect(prepared.width, 480);
      expect(prepared.height, 240);
      expect(image.decodePng(prepared.bytes)?.width, 800);
      expect(
        () => prepareWordImage(Uint8List.fromList([1, 2, 3])),
        throwsFormatException,
      );
      expect(
        () => prepareWordImage(Uint8List(20 * 1024 * 1024 + 1)),
        throwsFormatException,
      );
    },
  );

  test('table inserts at selected paragraph and rows/columns round trip', () {
    final doc = document()..insertTable(2, 2);
    expect(doc.isInTable, isTrue);
    doc.replaceParagraphText(1, 'Keep & <content>');
    selectCell(doc, 0);
    doc.tableAction('addRowBefore');
    expect(doc.plainText.split('Keep & <content>'), hasLength(2));
    expect(tables(reopen(doc)).single.findAllElements('w:tr'), hasLength(3));
    selectCell(doc, 0);
    doc.tableAction('addColumnAfter');
    expect(tables(reopen(doc)).single.findAllElements('w:tc'), hasLength(9));
    expect(doc.plainText, contains('Keep & <content>'));
    selectCell(doc, 1);
    doc.tableAction('deleteColumn');
    selectCell(doc, 0);
    doc.tableAction('deleteRow');
    expect(tables(reopen(doc)).single.findAllElements('w:tc'), hasLength(4));
    expect(doc.plainText, contains('Keep & <content>'));
  });

  test(
    'merge keeps both cell contents and image; split restores grid without duplicating content',
    () {
      final doc = document()..insertTable(2, 2);
      doc.replaceParagraphText(1, 'Left');
      doc.replaceParagraphText(2, 'Right');
      doc.selectText(2, 5, 5);
      doc.insertImage(png(255), 80, 40);
      selectCell(doc, 0);
      doc.tableAction('mergeRight');
      final merged = reopen(doc);
      expect(tables(merged).single.findAllElements('w:tc'), hasLength(3));
      expect(
        tables(
          merged,
        ).single.findAllElements('w:gridSpan').single.getAttribute('w:val'),
        '2',
      );
      expect(merged.plainText, contains('Left\nRight'));
      expect(merged.images.single.bytes, png(255));
      selectCell(doc, 0);
      doc.tableAction('splitCell');
      expect(tables(reopen(doc)).single.findAllElements('w:tc'), hasLength(4));
      expect(reopen(doc).images, hasLength(1));
      expect(reopen(doc).plainText.split('Right'), hasLength(2));
    },
  );

  test('column changes across horizontal merges preserve rectangular grid', () {
    final doc = document()..insertTable(2, 3);
    selectCell(doc, 0);
    doc.tableAction('mergeRight');
    // Second row, first column: insertion cuts through the first row's span.
    doc.selectText(4, 0, 0);
    doc.tableAction('addColumnAfter');
    expect(
      tables(
        reopen(doc),
      ).single.findAllElements('w:gridSpan').single.getAttribute('w:val'),
      '3',
    );
    doc.tableAction('deleteColumn');
    expect(
      tables(
        reopen(doc),
      ).single.findAllElements('w:gridSpan').single.getAttribute('w:val'),
      '2',
    );
  });

  test('last row/column deletion leaves an editable paragraph', () {
    for (final action in ['deleteRow', 'deleteColumn', 'deleteTable']) {
      final doc = document()..insertTable(1, 1);
      doc.tableAction(action);
      expect(tables(reopen(doc)), isEmpty);
      expect(doc.paragraphs, hasLength(2));
      expect(doc.isInTable, isFalse);
    }
  });

  test(
    'unsupported vertical merge refuses structural edit without modifying XML',
    () {
      final doc = document()..insertTable(2, 2);
      doc.package.patchXml('word/document.xml', (xml) {
        xml
            .findAllElements('w:tcPr')
            .first
            .children
            .add(
              XmlElement(XmlName('vMerge', 'w'), [
                XmlAttribute(XmlName('val', 'w'), 'restart'),
              ]),
            );
      });
      final before = doc.documentXml;
      expect(() => doc.tableAction('addRowAfter'), throwsStateError);
      expect(doc.documentXml, before);
    },
  );
}

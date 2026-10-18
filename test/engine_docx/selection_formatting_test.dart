import 'dart:convert';

import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import 'structured_document_test.dart' show fixture;

String? property(XmlElement run, String name, [String attribute = 'val']) =>
    run.findAllElements('w:$name').firstOrNull?.getAttribute('w:$attribute');

void main() {
  test(
    'format only selected characters across styled runs in a table cell',
    () {
      final doc = fixture();
      final otherParagraph = doc.paragraphs.first.toXmlString();
      doc.selectText(3, 2, 8); // Fi[rst it]em
      doc.setFontColor('#E53935');
      doc.setHighlightColor('cyan');
      doc.setFontFamily('Arial');
      doc.setFontSize(20);
      doc.toggleUnderline();
      final reopened = DocxDocument(OoxmlPackage.open(doc.package.encode()));
      expect(reopened.plainText, 'Report\nName\nValue\nFirst item\n100\nEnd');
      expect(reopened.paragraphs.first.toXmlString(), otherParagraph);
      final runs = reopened.paragraphs[3].findAllElements('w:r').toList();
      expect(runs.map(DocxDocument.paragraphText), ['Fi', 'rst', ' it', 'em']);
      for (final run in [runs[1], runs[2]]) {
        expect(property(run, 'color'), 'E53935');
        expect(property(run, 'highlight'), 'cyan');
        expect(property(run, 'rFonts', 'ascii'), 'Arial');
        expect(property(run, 'sz'), '40');
        expect(property(run, 'u'), 'single');
      }
      for (final run in [runs.first, runs.last]) {
        expect(property(run, 'color'), isNull);
        expect(property(run, 'highlight'), isNull);
        expect(property(run, 'sz'), isNull);
      }
      expect(runs.first.findAllElements('w:b'), isNotEmpty);
      expect(runs.last.findAllElements('w:i'), isNotEmpty);
      expect(reopened.package.partBytes('word/media/picture.png'), [1, 2, 3]);
    },
  );

  test('backwards selection, explicit off values, and highlight reset', () {
    final doc = fixture();
    doc.selectText(3, 5, 0);
    expect(doc.isBold, isTrue);
    doc.toggleBold();
    expect(doc.isBold, isFalse);
    doc.setHighlightColor('magenta');
    expect(doc.highlightColor, 'magenta');
    doc.setHighlightColor('none');
    expect(doc.highlightColor, 'none');
    expect(
      doc.paragraphs[3].findAllElements('w:b').first.getAttribute('w:val'),
      '0',
    );
    expect(wordHighlightColor('none'), isNull);
    expect(wordHighlightColor('cyan')?.toARGB32(), 0xFF00FFFF);
    expect(wordHighlightColor('darkYellow')?.toARGB32(), 0xFF808000);
  });

  test('font, alignment and indentation use selected paragraph', () {
    final doc = fixture()..selectedParagraphIndex = 4;
    final before = doc.paragraphs.first.toXmlString();
    doc.setFontSize(22);
    doc.setFontFamily('Arial');
    doc.setAlignment('center');
    doc.increaseIndent();
    expect(doc.fontSize, 22);
    expect(doc.fontFamily, 'Arial');
    expect(doc.alignment, 'center');
    expect(
      doc.paragraphs[4].findAllElements('w:ind').single.getAttribute('w:left'),
      '720',
    );
    doc.decreaseIndent();
    expect(
      doc.paragraphs[4].findAllElements('w:ind').single.getAttribute('w:left'),
      '0',
    );
    expect(doc.paragraphs.first.toXmlString(), before);
  });

  test(
    'copy, replace and delete are scoped to selection and keep surrounding styles',
    () {
      final doc = fixture();
      doc.selectText(3, 2, 8);
      expect(doc.selectedText, 'rst it');
      doc.replaceSelection('NEW');
      expect(DocxDocument.paragraphText(doc.paragraphs[3]), 'FiNEWem');
      expect(doc.selectionRange, (5, 5));
      doc.selectText(3, 2, 5);
      doc.replaceSelection('');
      expect(DocxDocument.paragraphText(doc.paragraphs[3]), 'Fiem');
      expect(doc.paragraphs.first.innerText, 'Report');
      expect(doc.paragraphs[4].innerText, '100');
      expect(doc.paragraphs[3].findAllElements('w:i'), isNotEmpty);
    },
  );

  test(
    'collapsed caret formats future typing without recoloring existing text',
    () {
      final doc = fixture();
      doc.selectText(3, 2, 2);
      final before = doc.documentXml;
      doc.setFontColor('#1E88E5');
      doc.setHighlightColor('green');
      expect(doc.documentXml, before);
      expect(doc.fontColor, '1E88E5');
      doc.replaceSelection('X');
      final runs = doc.paragraphs[3].findAllElements('w:r').toList();
      expect(
        runs.singleWhere((r) => property(r, 'color') == '1E88E5').innerText,
        'X',
      );
      expect(
        runs.singleWhere((r) => property(r, 'highlight') == 'green').innerText,
        'X',
      );
      doc.replaceSelection('Y');
      expect(DocxDocument.paragraphText(doc.paragraphs[3]), 'FiXYrst item');
      doc.selectText(3, 0, 1);
      expect(doc.fontColor, '000000');
    },
  );

  test('numbering uses OOXML definitions, relationship and content type', () {
    final doc = fixture()..selectedParagraphIndex = 4;
    final before = doc.plainText;
    doc.toggleNumberedList();
    expect(doc.isNumberedList, isTrue);
    expect(doc.isBulletList, isFalse);
    expect(doc.plainText, before);
    doc.selectedParagraphIndex = 5;
    doc.toggleNumberedList();
    expect(doc.listLabel(4), '1. ');
    expect(doc.listLabel(5), '2. ');
    doc.toggleBulletList();
    expect(doc.isBulletList, isTrue);
    expect(doc.listLabel(5), '• ');
    doc.toggleBulletList();
    expect(doc.isBulletList, isFalse);
    final reopened = DocxDocument(OoxmlPackage.open(doc.package.encode()));
    expect(reopened.plainText, before);
    expect(
      reopened.package
          .readXml('word/_rels/document.xml.rels')
          .rootElement
          .childElements
          .where((e) => e.getAttribute('Target') == 'numbering.xml')
          .length,
      1,
    );
    expect(
      reopened.package
          .readXml('[Content_Types].xml')
          .rootElement
          .childElements
          .where((e) => e.getAttribute('PartName') == '/word/numbering.xml')
          .length,
      1,
    );
  });
  test(
    'numbering preserves imported definitions and resolves relationship target',
    () {
      final doc = fixture()..selectedParagraphIndex = 4;
      const imported =
          '<w:abstractNum w:abstractNumId="31"><w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="bullet"/><w:lvlText w:val="*"/></w:lvl></w:abstractNum>';
      doc.package.addPart(
        'word/lists/custom.xml',
        utf8.encode(
          '<w:numbering xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">$imported<w:num w:numId="97"><w:abstractNumId w:val="31"/></w:num></w:numbering>',
        ),
      );
      doc.package.addPart(
        'word/_rels/document.xml.rels',
        utf8.encode(
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering" Target="lists/custom.xml"/><Relationship Id="rId2" Type="custom" Target="other.bin"/></Relationships>',
        ),
      );
      doc.toggleNumberedList();
      expect(doc.isNumberedList, isTrue);
      expect(doc.package.partNames, isNot(contains('word/numbering.xml')));
      final root = doc.package.readXml('word/lists/custom.xml').rootElement;
      expect(
        root
            .findAllElements('w:abstractNum')
            .firstWhere((e) => e.getAttribute('w:abstractNumId') == '31')
            .toXmlString(),
        imported,
      );
      expect(
        root.findAllElements('w:num').map((e) => e.getAttribute('w:numId')),
        containsAll(['97', '98']),
      );
      expect(
        doc.package
            .readXml('word/_rels/document.xml.rels')
            .rootElement
            .childElements
            .length,
        2,
      );
      expect(
        doc.package
            .readXml('[Content_Types].xml')
            .rootElement
            .childElements
            .single
            .getAttribute('PartName'),
        '/word/lists/custom.xml',
      );
    },
  );
}

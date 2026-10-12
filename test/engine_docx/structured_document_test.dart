import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

DocxDocument fixture() {
  final archive = Archive()
    ..addFile(
      ArchiveFile.bytes(
        'word/document.xml',
        utf8.encode('''
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
<w:body>
<w:p><w:r><w:rPr><w:b/></w:rPr><w:t>Report</w:t></w:r></w:p>
<w:tbl><w:tblGrid><w:gridCol w:w="2000"/><w:gridCol w:w="4000"/></w:tblGrid>
<w:tr><w:tc><w:p><w:r><w:t>Name</w:t></w:r></w:p></w:tc>
<w:tc><w:p><w:r><w:t>Value</w:t></w:r></w:p></w:tc></w:tr>
<w:tr><w:tc><w:p><w:r><w:rPr><w:b/></w:rPr><w:t>First</w:t></w:r><w:r><w:rPr><w:i/></w:rPr><w:t> item</w:t></w:r></w:p></w:tc>
<w:tc><w:p><w:r><w:t>100</w:t></w:r></w:p></w:tc></w:tr>
</w:tbl><w:p><w:r><w:t>End</w:t></w:r></w:p><w:sectPr/>
</w:body></w:document>'''),
      ),
    )
    ..addFile(ArchiveFile.bytes('word/media/picture.png', [1, 2, 3]));
  return DocxDocument(OoxmlPackage.open(ZipEncoder().encode(archive)));
}

void main() {
  test(
    'editing a table cell preserves other cells, runs and package parts',
    () {
      final document = fixture();
      final original = document.documentXml;
      expect(document.plainText, 'Report\nName\nValue\nFirst item\n100\nEnd');
      document.replaceParagraphText(3, 'First new item');
      final reopened = DocxDocument(
        OoxmlPackage.open(document.package.encode()),
      );
      expect(reopened.paragraphs.map(DocxDocument.paragraphText), [
        'Report',
        'Name',
        'Value',
        'First new item',
        '100',
        'End',
      ]);
      expect(reopened.xml.findAllElements('w:tbl').length, 1);
      expect(reopened.xml.findAllElements('w:tc').length, 4);
      expect(reopened.xml.findAllElements('w:b').length, 2);
      expect(reopened.xml.findAllElements('w:i').length, 1);
      expect(reopened.package.partBytes('word/media/picture.png'), [1, 2, 3]);
      document.restoreXml(original);
      expect(document.paragraphs[3].innerText, 'First item');
      expect(() => document.replacePlainText('flattened'), throwsStateError);
    },
  );

  test('edits across styled runs preserve suffix and encode breaks', () {
    final document = fixture();
    document.replaceParagraphText(3, 'FiXem');
    expect(DocxDocument.paragraphText(document.paragraphs[3]), 'FiXem');
    document.replaceParagraphText(3, 'A\nB\tC');
    final reopened = DocxDocument(OoxmlPackage.open(document.package.encode()));
    expect(DocxDocument.paragraphText(reopened.paragraphs[3]), 'A\nB\tC');
    expect(reopened.paragraphs[3].findAllElements('w:br').length, 1);
    expect(reopened.paragraphs[3].findAllElements('w:tab').length, 1);
    expect(reopened.paragraphs[4].innerText, '100');
    document.replaceParagraphText(3, '');
    document.replaceParagraphText(3, 'Restored');
    expect(DocxDocument.paragraphText(document.paragraphs[3]), 'Restored');
  });

  test('append creates a paragraph without flattening the table', () {
    final document = fixture();
    document.appendPlainText('New paragraph');
    expect(document.paragraphs.length, 7);
    expect(document.paragraphs[3].innerText, 'First item');
    expect(document.xml.findAllElements('w:tbl').length, 1);
    final body = document.xml.findAllElements('w:body').single;
    expect(body.childElements.last.name.local, 'sectPr');
  });

  testWidgets('table cells stay independently editable and undo restores UI', (
    tester,
  ) async {
    final document = fixture();
    String? before;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WordEditorSurface(
            document: document,
            onEdit: (oldXml, newXml) {
              before = oldXml;
            },
          ),
        ),
      ),
    );
    expect(find.byType(TextField), findsNWidgets(6));
    await tester.enterText(find.byType(TextField).at(3), 'Changed cell');
    await tester.pump();
    expect(document.paragraphs[3].innerText, 'Changed cell');
    expect(document.paragraphs[4].innerText, '100');
    document.restoreXml(before!);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WordEditorSurface(document: document)),
      ),
    );
    await tester.pump();
    expect(find.text('First item'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

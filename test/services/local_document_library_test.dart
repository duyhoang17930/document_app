import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/services/local_document_library.dart';

void main() {
  test('generated templates are readable OOXML packages', () {
    final docx = OoxmlPackage.open(LocalDocumentFactory.docx(text: 'Hello'));
    final xlsx = OoxmlPackage.open(LocalDocumentFactory.xlsx());
    final pptx = OoxmlPackage.open(
      LocalDocumentFactory.pptx(text: 'Presentation'),
    );

    expect(utf8.decode(docx.partBytes('word/document.xml')), contains('Hello'));
    expect(utf8.decode(xlsx.partBytes('xl/worksheets/sheet1.xml')), isNotEmpty);
    expect(
      utf8.decode(pptx.partBytes('ppt/slides/slide1.xml')),
      contains('Presentation'),
    );
  });
}

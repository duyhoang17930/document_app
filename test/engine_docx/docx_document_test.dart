import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('projects and patches Word text while preserving other parts', () {
    final archive = Archive()
      ..addFile(
        ArchiveFile.bytes(
          'word/document.xml',
          utf8.encode(
            '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body><w:p><w:r><w:t>before</w:t></w:r></w:p></w:body></w:document>',
          ),
        ),
      )
      ..addFile(ArchiveFile.bytes('custom.bin', <int>[9, 8, 7]));
    final document = DocxDocument(
      OoxmlPackage.open(ZipEncoder().encode(archive)),
    );

    expect(document.plainText, 'before');
    document.replacePlainText('after');
    final reopened = DocxDocument(OoxmlPackage.open(document.package.encode()));

    expect(reopened.plainText, 'after');
    expect(reopened.package.partBytes('custom.bin'), <int>[9, 8, 7]);
  });
}

import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('projects and patches slide text while preserving other parts', () {
    final archive = Archive()
      ..addFile(
        ArchiveFile.bytes(
          'ppt/slides/slide1.xml',
          utf8.encode('<p:sld xmlns:a="urn:test"><a:t>before</a:t></p:sld>'),
        ),
      )
      ..addFile(
        ArchiveFile.bytes(
          'ppt/slides/slide10.xml',
          utf8.encode('<p:sld xmlns:a="urn:test"><a:t>ten</a:t></p:sld>'),
        ),
      )
      ..addFile(
        ArchiveFile.bytes(
          'ppt/slides/slide2.xml',
          utf8.encode('<p:sld xmlns:a="urn:test"><a:t>two</a:t></p:sld>'),
        ),
      )
      ..addFile(ArchiveFile.bytes('custom.bin', <int>[2, 4, 6]));
    final document = PresentationDocument(
      OoxmlPackage.open(ZipEncoder().encode(archive)),
    );

    expect(document.slideTexts, ['before', 'two', 'ten']);
    document.replaceSlideText('ppt/slides/slide1.xml', 'after');
    final reopened = PresentationDocument(
      OoxmlPackage.open(document.package.encode()),
    );

    expect(reopened.slideTexts, ['after', 'two', 'ten']);
    expect(reopened.package.partBytes('custom.bin'), <int>[2, 4, 6]);
  });
}

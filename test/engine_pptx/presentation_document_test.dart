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

  test('snapshots and restores text styling and slide formatting', () {
    final archive = Archive()
      ..addFile(
        ArchiveFile.bytes(
          'ppt/slides/slide1.xml',
          utf8.encode(
            '<p:sld xmlns:p="urn:p" xmlns:a="urn:a">'
            '<a:r><a:rPr/><a:t>before</a:t></a:r></p:sld>',
          ),
        ),
      );
    final document = PresentationDocument(
      OoxmlPackage.open(ZipEncoder().encode(archive)),
    );

    final snapshot = document.snapshot();
    document.toggleTextStyle('ppt/slides/slide1.xml', 'Bold');
    document.setSlideFormat(
      'ppt/slides/slide1.xml',
      background: 'blue',
      border: true,
      layer: 1,
    );

    expect(document.textStyleFor('ppt/slides/slide1.xml').bold, isTrue);
    expect(document.slideFormatFor('ppt/slides/slide1.xml').background, 'blue');
    expect(
      utf8.decode(document.package.partBytes('ppt/slides/slide1.xml')),
      contains('b="1"'),
    );

    document.restore(snapshot);

    expect(document.textStyleFor('ppt/slides/slide1.xml').bold, isFalse);
    expect(
      document.slideFormatFor('ppt/slides/slide1.xml').background,
      'white',
    );
    expect(document.readSlideText('ppt/slides/slide1.xml'), 'before');
  });

  test('inserts a native shape while preserving unrelated package parts', () {
    final archive = Archive()
      ..addFile(
        ArchiveFile.bytes(
          'ppt/slides/slide1.xml',
          utf8.encode(
            '<p:sld xmlns:p="urn:p" xmlns:a="urn:a">'
            '<p:cSld><p:spTree/></p:cSld></p:sld>',
          ),
        ),
      )
      ..addFile(ArchiveFile.bytes('custom.bin', <int>[7, 8, 9]));
    final document = PresentationDocument(
      OoxmlPackage.open(ZipEncoder().encode(archive)),
    );

    document.insertShape('ppt/slides/slide1.xml', 'Rounded rectangle');

    final slide = utf8.decode(
      document.package.partBytes('ppt/slides/slide1.xml'),
    );
    expect(slide, contains('prst="roundRect"'));
    expect(document.package.partBytes('custom.bin'), <int>[7, 8, 9]);
  });
}

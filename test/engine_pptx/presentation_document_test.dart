import 'dart:convert';
import 'dart:typed_data';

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
          utf8.encode(
            '<p:sld xmlns:p="urn:p" xmlns:a="urn:test"><p:cSld><p:spTree><p:sp><p:txBody><a:bodyPr/><a:p><a:r><a:t>before</a:t></a:r></a:p></p:txBody></p:sp></p:spTree></p:cSld></p:sld>',
          ),
        ),
      )
      ..addFile(
        ArchiveFile.bytes(
          'ppt/slides/slide10.xml',
          utf8.encode(
            '<p:sld xmlns:p="urn:p" xmlns:a="urn:test"><p:cSld><p:spTree><p:sp><p:txBody><a:bodyPr/><a:p><a:r><a:t>ten</a:t></a:r></a:p></p:txBody></p:sp></p:spTree></p:cSld></p:sld>',
          ),
        ),
      )
      ..addFile(
        ArchiveFile.bytes(
          'ppt/slides/slide2.xml',
          utf8.encode(
            '<p:sld xmlns:p="urn:p" xmlns:a="urn:test"><p:cSld><p:spTree><p:sp><p:txBody><a:bodyPr/><a:p><a:r><a:t>two</a:t></a:r></a:p></p:txBody></p:sp></p:spTree></p:cSld></p:sld>',
          ),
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

  test('embeds a native slide image and resolves it through relationships', () {
    final archive = Archive()
      ..addFile(
        ArchiveFile.bytes(
          'ppt/slides/slide1.xml',
          utf8.encode(
            '<p:sld xmlns:p="urn:p" xmlns:a="urn:a" xmlns:r="urn:r">'
            '<p:cSld><p:spTree/></p:cSld></p:sld>',
          ),
        ),
      )
      ..addFile(
        ArchiveFile.bytes(
          '[Content_Types].xml',
          utf8.encode('<Types><Default Extension="xml"/></Types>'),
        ),
      );
    final document = PresentationDocument(
      OoxmlPackage.open(ZipEncoder().encode(archive)),
    );

    document.insertImage(
      'ppt/slides/slide1.xml',
      Uint8List.fromList(<int>[1, 2, 3, 4]),
      extension: 'png',
    );

    expect(document.imageCount('ppt/slides/slide1.xml'), 1);
    expect(document.imageBytes('ppt/slides/slide1.xml'), [
      <int>[1, 2, 3, 4],
    ]);
    expect(
      utf8.decode(document.package.partBytes('[Content_Types].xml')),
      contains('image/png'),
    );
  });
}

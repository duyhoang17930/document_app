import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

const ns = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
DocxDocument fixture(String body, {String prefix = 'w'}) {
  final binding = prefix.isEmpty ? 'xmlns' : 'xmlns:$prefix';
  final tag = prefix.isEmpty ? '' : '$prefix:';
  final archive = Archive()
    ..addFile(
      ArchiveFile.bytes(
        'word/document.xml',
        utf8.encode(
          '<${tag}document $binding="$ns" xmlns:x="urn:opaque"><${tag}body>$body</${tag}body></${tag}document>',
        ),
      ),
    );
  archive.addFile(ArchiveFile.bytes('custom/opaque.bin', [0, 255, 128, 42]));
  return DocxDocument(OoxmlPackage.open(ZipEncoder().encode(archive)));
}

void main() {
  for (final kind in ['page', 'column']) {
    for (final value in ['AX\nB', 'A\nXB', 'A\nBX']) {
      test(
        'edit $value retains $kind break and opaque content after reopening',
        () {
          final doc = fixture(
            '<w:p><w:r><w:t>A</w:t><w:br w:type="$kind" w:clear="all" x:id="keep"/><w:t>B</w:t><w:drawing><x:payload>opaque</x:payload></w:drawing></w:r></w:p>',
          );
          final drawing = doc.xml
              .findAllElements('w:drawing')
              .single
              .toXmlString();
          doc.replaceParagraphText(0, value);
          final reopened = DocxDocument(
            OoxmlPackage.open(doc.package.encode()),
          );
          final br = reopened.xml.findAllElements('w:br').single;
          expect(br.getAttribute('w:type'), kind);
          expect(br.getAttribute('w:clear'), 'all');
          expect(br.getAttribute('x:id'), 'keep');
          expect(reopened.plainText, value);
          expect(
            reopened.xml.findAllElements('w:drawing').single.toXmlString(),
            drawing,
          );
          expect(reopened.package.partBytes('custom/opaque.bin'), [
            0,
            255,
            128,
            42,
          ]);
        },
      );
    }
  }
  test('explicitly deleting a break removes it; restoring XML restores it', () {
    final doc = fixture(
      '<w:p><w:r><w:t>A</w:t><w:br w:type="page"/><w:t>B</w:t></w:r></w:p>',
    );
    final before = doc.documentXml;
    doc.replaceParagraphText(0, 'AB');
    expect(doc.xml.findAllElements('w:br'), isEmpty);
    doc.restoreXml(before);
    expect(
      doc.xml.findAllElements('w:br').single.getAttribute('w:type'),
      'page',
    );
  });
  for (final prefix in ['', 'word']) {
    test(
      'editing and formatting support ${prefix.isEmpty ? 'default' : prefix} namespace',
      () {
        final tag = prefix.isEmpty ? '' : '$prefix:';
        final doc = fixture(
          '<${tag}p><${tag}r><${tag}t>A &amp; B</${tag}t></${tag}r><x:t>untouched</x:t></${tag}p>',
          prefix: prefix,
        );
        expect(doc.plainText, 'A & B');
        doc.replaceParagraphText(0, 'A < B\tC\nD');
        doc.selectText(0, 0, 1);
        doc.setFontColor('#E53935');
        final reopened = DocxDocument(OoxmlPackage.open(doc.package.encode()));
        expect(reopened.plainText, 'A < B\tC\nD');
        expect(
          reopened.xml.findAllElements('x:t').single.innerText,
          'untouched',
        );
        final color = reopened.xml.descendants
            .whereType<XmlElement>()
            .singleWhere((e) => e.name.local == 'color');
        expect(color.namespaceUri, ns);
        expect(color.getAttribute('val', namespace: ns), 'E53935');
      },
    );
  }
  test('append and empty paragraph encode tabs and line breaks', () {
    final doc = fixture('<w:p/>');
    doc.replaceParagraphText(0, 'A\tB\nC');
    doc.appendPlainText('D\tE\nF');
    final reopened = DocxDocument(OoxmlPackage.open(doc.package.encode()));
    expect(reopened.plainText, 'A\tB\nC\nD\tE\nF');
    expect(reopened.xml.findAllElements('w:tab').length, 2);
    expect(reopened.xml.findAllElements('w:br').length, 2);
  });
  test('formatting preserves extension attributes and namespace bindings', () {
    final doc = fixture(
      '<w:p><w:r><w:rPr><w:color w:val="000000" x:val="opaque" x:metadata="keep"><x:child/></w:color></w:rPr><w:t>Text</w:t></w:r></w:p>',
    );
    doc.selectText(0, 0, 4);
    doc.setFontColor('#E53935');
    final reopened = DocxDocument(OoxmlPackage.open(doc.package.encode()));
    final color = reopened.xml.findAllElements('w:color').single;
    expect(color.getAttribute('w:val'), 'E53935');
    expect(color.getAttribute('x:val'), 'opaque');
    expect(color.getAttribute('x:metadata'), 'keep');
    expect(color.findAllElements('x:child'), hasLength(1));
  });
  test(
    'text hidden in an opaque subtree is never edited as visible Word text',
    () {
      final doc = fixture(
        '<w:p><w:r><w:t>Visible</w:t></w:r><x:payload><w:r><w:t>Opaque</w:t></w:r><w:p><w:r><w:t>Nested</w:t></w:r></w:p></x:payload></w:p>',
      );
      final opaque = doc.xml.findAllElements('x:payload').single.toXmlString();
      expect(doc.paragraphs, hasLength(1));
      expect(doc.plainText, 'Visible');
      doc.replaceParagraphText(0, 'Edited');
      expect(doc.xml.findAllElements('x:payload').single.toXmlString(), opaque);
      expect(doc.plainText, 'Edited');
    },
  );
  test(
    'default-namespace document generates namespaced numbering attributes',
    () {
      final doc = fixture('<p><r><t>Item</t></r></p>', prefix: '');
      doc.toggleNumberedList();
      final reopened = DocxDocument(OoxmlPackage.open(doc.package.encode()));
      expect(reopened.isNumberedList, isTrue);
      final id = reopened.xml.descendants.whereType<XmlElement>().singleWhere(
        (e) => e.name.local == 'numId',
      );
      expect(id.getAttribute('val', namespace: ns), isNotNull);
    },
  );
  test('UTF-16 XML patches become consistently declared UTF-8', () {
    final text =
        '<?xml version="1.0" encoding="UTF-16"?><w:document xmlns:w="$ns"><w:body><w:p><w:r><w:t>Tiếng Việt 😀</w:t></w:r></w:p></w:body></w:document>';
    for (final little in [true, false]) {
      final bytes = BytesBuilder()..add(little ? [255, 254] : [254, 255]);
      for (final unit in text.codeUnits) {
        bytes.add(little ? [unit & 255, unit >> 8] : [unit >> 8, unit & 255]);
      }
      final archive = Archive()
        ..addFile(ArchiveFile.bytes('word/document.xml', bytes.takeBytes()));
      final doc = DocxDocument(OoxmlPackage.open(ZipEncoder().encode(archive)));
      expect(doc.plainText, 'Tiếng Việt 😀');
      doc.replaceParagraphText(0, 'Đã sửa 😀');
      final reopened = DocxDocument(OoxmlPackage.open(doc.package.encode()));
      expect(reopened.plainText, 'Đã sửa 😀');
      expect(
        utf8.decode(reopened.package.partBytes('word/document.xml')),
        contains('encoding="UTF-8"'),
      );
    }
  });
  test(
    'local text namespace survives splitting without duplicating extension IDs',
    () {
      final doc = fixture(
        '<w:p><w:r><local:t xmlns:local="$ns" x:id="unique">AB</local:t></w:r></w:p>',
      );
      doc.replaceParagraphText(0, 'A\nB');
      final reopened = DocxDocument(OoxmlPackage.open(doc.package.encode()));
      expect(reopened.plainText, 'A\nB');
      final br = reopened.xml.descendants.whereType<XmlElement>().singleWhere(
        (e) => e.name.local == 'br',
      );
      expect(br.namespaceUri, ns);
      expect(
        reopened.xml.descendants.whereType<XmlElement>().where(
          (e) => e.getAttribute('x:id') == 'unique',
        ),
        hasLength(1),
      );
    },
  );
  test('formatting visible text skips an opaque run before it', () {
    final doc = fixture(
      '<w:p><x:payload><w:r><w:t>Opaque</w:t></w:r></x:payload><w:r><w:t>Visible</w:t></w:r></w:p>',
    );
    final opaque = doc.xml.findAllElements('x:payload').single.toXmlString();
    doc.selectText(0, 0, 7);
    doc.setFontColor('#E53935');
    expect(doc.xml.findAllElements('x:payload').single.toXmlString(), opaque);
    expect(
      doc.xml.findAllElements('w:color').single.getAttribute('w:val'),
      'E53935',
    );
    expect(doc.plainText, 'Visible');
  });
}

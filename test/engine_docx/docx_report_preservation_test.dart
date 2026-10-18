import 'package:document_app/engines/docx/src/docx_export_preserver.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';
import 'docx_export_preserver_test.dart' as fixture;

const _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
const _w14 = 'http://schemas.microsoft.com/office/word/2010/wordml';

OoxmlPackage document(String body) {
  final result = OoxmlPackage.open(fixture.package(''));
  result.patchXml('word/document.xml', (xml) {
    xml.rootElement.setAttribute('xmlns:w14', _w14);
    final target = xml.findAllElements('w:body').single;
    target.children.clear();
    target.children.addAll(
      XmlDocument.parse(
        '<w:body xmlns:w="$_w" xmlns:w14="$_w14">$body</w:body>',
      ).rootElement.children.map((e) => e.copy()),
    );
  });
  return result;
}

String field({bool original = true, String command = 'PAGEREF target'}) {
  String r(String content) =>
      '<w:r>${original ? '<w:rPr><w:webHidden/></w:rPr>' : ''}$content</w:r>';
  return '<w:p w14:paraId="F1">'
      '${r('<w:fldChar w:fldCharType="begin"/>')}'
      '${r('<w:instrText${original ? '' : ' xml:space="preserve"'}> $command </w:instrText>')}'
      '${r('<w:fldChar w:fldCharType="separate"/>')}'
      '<w:r><w:t>FIELD-RESULT</w:t></w:r>'
      '${r('<w:fldChar w:fldCharType="end"/>')}'
      '${original ? r('') : ''}</w:p>';
}

String cell(String id, String text, {int? margin}) =>
    '<w:tc><w:tcPr>${margin == null ? '' : '<w:tcMar><w:left w:w="$margin" w:type="dxa"/></w:tcMar>'}</w:tcPr>'
    '<w:p w14:paraId="$id"><w:r><w:t>$text</w:t></w:r></w:p></w:tc>';

void main() {
  test(
    'report fields, web-only properties and cached breaks retain edits through two saves',
    () {
      final before = document(
        '<w:p w14:paraId="A"><w:r><w:t>Old</w:t><w:lastRenderedPageBreak/></w:r></w:p>${field()}',
      );
      final raw = document(
        '<w:p w14:paraId="A"><w:r><w:t>Edited</w:t><w:br w:type="page"/></w:r></w:p>${field(original: false)}',
      );
      final saved = preserveDocxExport((before.encode(), raw.encode()));
      validateDocxBytes(saved);
      final xml = OoxmlPackage.open(saved).readXml('word/document.xml');
      expect(xml.rootElement.innerText, contains('Edited'));
      expect(xml.findAllElements('w:webHidden').length, 5);
      expect(
        xml
            .findAllElements('w:instrText')
            .single
            .getAttribute(
              'space',
              namespace: 'http://www.w3.org/XML/1998/namespace',
            ),
        isNull,
      );
      expect(
        xml.findAllElements('w:br').single.getAttribute('type', namespace: _w),
        'page',
      );
      expect(preserveDocxExport((saved, raw.encode())), saved);
    },
  );

  test('changed field instructions remain rejected', () {
    expect(
      () => preserveDocxExport((
        document(field()).encode(),
        document(field(original: false, command: 'PAGEREF changed')).encode(),
      )),
      throwsStateError,
    );
  });

  test('cell margins follow identities when cells reorder and text changes', () {
    final before = document(
      '<w:tbl><w:tr>${cell('A', 'Old A', margin: 100)}${cell('B', 'Old B', margin: 200)}</w:tr></w:tbl>',
    );
    final raw = document(
      '<w:tbl><w:tr>${cell('B', 'Edited B')}${cell('A', 'Edited A')}</w:tr></w:tbl>',
    );
    final result = OoxmlPackage.open(
      preserveDocxExport((before.encode(), raw.encode())),
    );
    final cells = result
        .readXml('word/document.xml')
        .findAllElements('w:tc')
        .toList();
    expect(cells.first.innerText, 'Edited B');
    expect(
      cells.map(
        (c) =>
            c.findAllElements('w:left').single.getAttribute('w', namespace: _w),
      ),
      ['200', '100'],
    );
    for (final altered in [
      '<w:tbl><w:tr><w:tc><w:p w14:paraId="A"/><w:p w14:paraId="B"/></w:tc></w:tr></w:tbl>',
      '<w:tbl><w:tr>${cell('A', 'A', margin: 999)}${cell('B', 'B')}</w:tr></w:tbl>',
      '<w:tbl><w:tr>${cell('A', 'A')}${cell('A', 'duplicate')}${cell('B', 'B')}</w:tr></w:tbl>',
    ]) {
      expect(
        () => preserveDocxExport((before.encode(), document(altered).encode())),
        throwsStateError,
      );
    }
  });

  test(
    'numbering cleanup metadata is restored while changed metadata is rejected',
    () {
      final before = document('<w:p/>'), after = document('<w:p/>');
      void numbering(OoxmlPackage package, String content) {
        package.addPart(
          'word/numbering.xml',
          XmlDocument.parse(
            '<w:numbering xmlns:w="$_w">$content</w:numbering>',
          ).toXmlString().codeUnits,
        );
        package.patchXml('word/_rels/document.xml.rels', (xml) {
          xml.rootElement.children.add(
            XmlElement(XmlName('Relationship'), [
              XmlAttribute(XmlName('Id'), 'numbering'),
              XmlAttribute(
                XmlName('Type'),
                'http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering',
              ),
              XmlAttribute(XmlName('Target'), 'numbering.xml'),
            ]),
          );
        });
      }

      numbering(before, '<w:numIdMacAtCleanup w:val="4"/>');
      numbering(after, '');
      final saved = OoxmlPackage.open(
        preserveDocxExport((before.encode(), after.encode())),
      );
      expect(
        saved
            .readXml('word/numbering.xml')
            .findAllElements('w:numIdMacAtCleanup')
            .single
            .getAttribute('val', namespace: _w),
        '4',
      );
      after.patchXml(
        'word/numbering.xml',
        (xml) => xml.rootElement.children.add(
          XmlDocument.parse(
            '<w:numIdMacAtCleanup xmlns:w="$_w" w:val="5"/>',
          ).rootElement.copy(),
        ),
      );
      expect(
        () => preserveDocxExport((before.encode(), after.encode())),
        throwsStateError,
      );
    },
  );
}

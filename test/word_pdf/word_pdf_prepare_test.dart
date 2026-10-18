import 'package:document_app/engines/docx/src/drawing/docx_drawing_codec.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_prepare.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';
import '../support/word_pdf_fixture.dart';

void main() {
  testWidgets(
    'legacy ink on a break-only paragraph gets a render-only origin',
    (tester) async {
      await tester.runAsync(() async {
        final source = await wordPdfFixture(breakOnlyInk: true);
        final original = List<int>.of(source);
        final prepared = prepareWordPdfDocument(source);
        expect(source, original);
        expect(prepared.ink, prepareDrawingDocument(source).ink);
        String xml(List<int> bytes) =>
            OoxmlPackage.open(bytes).readXml('word/document.xml').toXmlString();
        expect(xml(source), isNot(contains('\u200B')));
        final doc = XmlDocument.parse(xml(prepared.bytes));
        final origins = doc.descendants.whereType<XmlText>().where(
          (e) => e.value == '\u200B',
        );
        expect(origins, hasLength(1));
        expect(
          origins.single.parentElement!.parentElement!.parentElement!
              .getAttribute(
                'paraId',
                namespace:
                    'http://schemas.microsoft.com/office/word/2010/wordml',
              ),
          'A1FF0001',
        );
        expect(
          xml(prepareWordPdfDocument(prepared.bytes).bytes).split('\u200B'),
          hasLength(2),
        );
      });
    },
  );
}

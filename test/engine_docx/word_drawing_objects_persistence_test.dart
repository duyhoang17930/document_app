import 'dart:convert';
import 'package:xml/xml.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/engines/docx/src/docx_document.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/engines/docx/src/drawing/docx_drawing_codec.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_model.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_preview.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/services/local_document_library.dart';

void main() {
  testWidgets(
    'old vectors save as independent previews, reopen/edit/save twice without duplicates',
    (t) async {
      final doc =
          DocxDocument(
              OoxmlPackage.open(LocalDocumentFactory.docx(text: 'Page one')),
            )
            ..appendPlainText('Page two')
            ..appendPlainText('Page three');
      final prepared = prepareDrawingDocument(doc.package.encode());
      final ids = DocxDocument(
        OoxmlPackage.open(prepared.bytes),
      ).paragraphs.indexed.map((p) => drawingParagraphId(p.$2, p.$1)).toList();
      final legacy = jsonEncode({
        'version': 1,
        'strokes': List.generate(
          4,
          (i) => {
            'paragraph': ids[i % 3],
            'color': 0xffff0000,
            'width': 3,
            'points': [
              [10.0 + i * 20, 10.0],
              [20.0 + i * 20, 20.0],
            ],
          },
        ),
      });
      final model = WordDrawingModel()..restore(legacy);
      final original = model.encode();
      var bytes = prepared.bytes;
      for (var pass = 0; pass < 2; pass++) {
        final previews = await t.runAsync(
          () => renderDrawingPreviews(model.encode()),
        );
        expect(previews!.length, 4);
        bytes = encodeDrawingDocument((bytes, model.encode(), previews));
        validateDocxBytes(bytes);
        final saved = OoxmlPackage.open(bytes);
        final xml = saved.readXml('word/document.xml');
        expect(xml.findAllElements('wp:anchor').length, 4);
        expect(
          xml
              .findAllElements('wp:anchor')
              .map((a) => a.getAttribute('relativeHeight'))
              .toSet()
              .length,
          4,
        );
        expect(
          xml
              .findAllElements('wp:docPr')
              .every(
                (p) => p.getAttribute('name')!.startsWith('DocumentApp Ink '),
              ),
          isTrue,
        );
        final reopened = prepareDrawingDocument(bytes);
        model.restore(reopened.ink!);
        expect(model.strokes.length, 4);
        if (pass == 0) {
          model.select(model.strokes[1].id);
          final unaffected = [
            model.strokes[0].toJson(),
            model.strokes[2].toJson(),
            model.strokes[3].toJson(),
          ];
          model.selected!.points[0] += const Offset(10, 20);
          expect([
            model.strokes[0].toJson(),
            model.strokes[2].toJson(),
            model.strokes[3].toJson(),
          ], unaffected);
          expect(model.encode(), isNot(original));
        }
        bytes = reopened.bytes;
      }
    },
  );
  test(
    'fragment preview is inserted at its character anchor and preserves formatted text',
    () {
      final prepared = prepareDrawingDocument(
        LocalDocumentFactory.docx(text: 'abcdef'),
      );
      final doc = DocxDocument(OoxmlPackage.open(prepared.bytes));
      final id = drawingParagraphId(doc.paragraphs.single, 0);
      final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
      );
      final encoded = encodeDrawingDocument((
        prepared.bytes,
        WordDrawingModel().encode(),
        [DrawingPreview(id, png, 4, 5, 10, 10, position: 3)],
      ));
      validateDocxBytes(encoded);
      final saved = OoxmlPackage.open(encoded);
      final xml = saved.readXml('word/document.xml');
      expect(xml.findAllElements('w:t').map((e) => e.innerText), [
        'abc',
        'def',
      ]);
      expect(
        xml.findAllElements('wp:positionV').single.getAttribute('relativeFrom'),
        'line',
      );
      expect(
        DocxDocument(
          OoxmlPackage.open(prepareDrawingDocument(encoded).bytes),
        ).plainText,
        'abcdef',
      );
    },
  );
}

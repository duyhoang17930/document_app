import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';
import 'package:document_app/engines/docx/src/drawing/docx_drawing_codec.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_model.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_object.dart';
import 'package:document_app/engines/docx/src/docx_document.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/engines/docx/src/docx_export_preserver.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/services/local_document_library.dart';

final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
);

void main() {
  test('finishing preserves independent objects and paragraph coordinates', () {
    final sketch = WordDrawingModel()
      ..strokes.addAll([
        WordDrawingStroke(
          paragraph: 'A',
          points: [const Offset(1, 2)],
          color: Colors.red,
          strokeWidth: 3,
        ),
        WordDrawingStroke(
          paragraph: 'B',
          points: [const Offset(5, 6)],
          color: Colors.blue,
          strokeWidth: 3,
        ),
      ]);
    final original = sketch.encode();
    final merged = WordDrawingModel()
      ..restore(
        drawingObjectSnapshot(original, const [
          WordDrawingAnchor('A', Rect.fromLTWH(10, 10, 200, 20), 1),
          WordDrawingAnchor('B', Rect.fromLTWH(110, 210, 200, 20), 2),
        ]),
      );
    expect(merged.strokes.map((s) => s.paragraph).toSet(), {'A', 'B'});
    expect(merged.strokes.map((s) => s.id).toSet().length, 2);
    expect(merged.strokes.last.points.single, const Offset(5, 6));
    expect(merged.strokes.last.strokeWidth, 3);
    expect(sketch.encode(), original);
  });
  test(
    'drawing, moving and clearing undo/redo and saved snapshot semantics',
    () {
      final model = WordDrawingModel();
      final history = WordDrawingHistory(model);
      model.strokes.add(
        WordDrawingStroke(
          points: [const Offset(5, 10), const Offset(20, 30)],
          color: Colors.red,
          strokeWidth: 3,
          paragraph: 'A',
        ),
      );
      history.commit();
      expect(history.isDirty, isTrue);
      final saved = model.encode();
      history.markSaved(saved);
      model.strokes.first.points[0] += const Offset(10, 10);
      history.commit();
      expect(history.isDirty, isTrue);
      history.undo();
      expect(model.encode(), saved);
      expect(history.isDirty, isFalse);
      history.redo();
      expect(model.strokes.first.points.first, const Offset(15, 20));
      model.clear();
      history.commit();
      expect(model.strokes, isEmpty);
      history.undo();
      expect(model.strokes.length, 1);
      // Marking an older snapshot must not swallow new edits.
      history.markSaved(saved);
      expect(history.isDirty, isTrue);
    },
  );

  test(
    'viewport transform keeps document points stable through scroll/zoom',
    () {
      const first = WordDrawingAnchor(
        'A',
        Rect.fromLTWH(10, 100, 300, 30),
        0.5,
      );
      const second = WordDrawingAnchor(
        'A',
        Rect.fromLTWH(20, -100, 600, 60),
        1,
      );
      final point = first.toDocument(const Offset(60, 120));
      expect(point, const Offset(100, 40));
      expect(second.toViewport(point), const Offset(120, -60));
    },
  );

  test(
    'vectors and paragraph anchored PNG survive save/reopen without duplication',
    () {
      final source = OoxmlPackage.open(
        LocalDocumentFactory.docx(text: 'Keep me'),
      );
      source.addPart('custom/opaque.bin', [1, 2, 3]);
      final prepared = prepareDrawingDocument(source.encode());
      final doc = DocxDocument(OoxmlPackage.open(prepared.bytes));
      final anchor = drawingParagraphId(doc.paragraphs.first, 0);
      final model = WordDrawingModel()
        ..strokes.add(
          WordDrawingStroke(
            points: [const Offset(10, 20), const Offset(30, 40)],
            color: Colors.red,
            strokeWidth: 3,
            paragraph: anchor,
          ),
        );
      final preview = DrawingPreview(anchor, png, 8, 18, 24, 24);
      Uint8List save(Uint8List bytes) =>
          encodeDrawingDocument((bytes, model.encode(), [preview]));
      final saved = save(prepared.bytes);
      validateDocxBytes(saved);
      final package = OoxmlPackage.open(saved);
      expect(
        package
            .readXml('word/document.xml')
            .findAllElements('wp:anchor')
            .length,
        1,
      );
      expect(package.partBytes('custom/opaque.bin'), [1, 2, 3]);
      final restored = prepareDrawingDocument(saved);
      expect(restored.ink, model.encode());
      final editable = DocxDocument(OoxmlPackage.open(restored.bytes));
      expect(editable.plainText, 'Keep me');
      expect(editable.images, isEmpty);
      final again = save(restored.bytes);
      validateDocxBytes(again);
      expect(
        OoxmlPackage.open(
          again,
        ).readXml('word/document.xml').findAllElements('wp:anchor').length,
        1,
      );
      // Simulate mobile source preservation before applying the latest ink.
      final preserved = preserveDocxExport((restored.bytes, restored.bytes));
      final empty = WordDrawingModel().encode();
      final cleared = encodeDrawingDocument((preserved, empty, []));
      validateDocxBytes(cleared);
      expect(prepareDrawingDocument(cleared).ink, empty);
      expect(
        OoxmlPackage.open(
          cleared,
        ).readXml('word/document.xml').findAllElements('wp:anchor'),
        isEmpty,
      );
    },
  );

  test(
    'stripping our preview preserves text merged into the same run by Word',
    () {
      final original = prepareDrawingDocument(
        LocalDocumentFactory.docx(text: 'Text'),
      );
      final anchor = drawingParagraphId(
        DocxDocument(OoxmlPackage.open(original.bytes)).paragraphs.first,
        0,
      );
      final saved = encodeDrawingDocument((
        original.bytes,
        WordDrawingModel().encode(),
        [DrawingPreview(anchor, png, 0, 0, 10, 10)],
      ));
      final package = OoxmlPackage.open(saved);
      package.patchXml('word/document.xml', (doc) {
        final run = doc
            .findAllElements('wp:anchor')
            .single
            .ancestors
            .whereType<XmlElement>()
            .firstWhere((e) => e.name.local == 'r');
        run.children.add(
          XmlElement(XmlName('t', run.name.prefix), [], [XmlText('Merged')]),
        );
      });
      final stripped = prepareDrawingDocument(package.encode());
      expect(
        DocxDocument(OoxmlPackage.open(stripped.bytes)).plainText,
        'MergedText',
      );
    },
  );

  test(
    'invalid or future vector formats are rejected without partial mutation',
    () {
      final model = WordDrawingModel();
      final before = model.encode();
      expect(
        () => model.restore('{"version":2,"strokes":[]}'),
        throwsFormatException,
      );
      expect(model.encode(), before);
      expect(
        () => model.restore(
          jsonEncode({
            'version': 1,
            'strokes': [
              {
                'paragraph': 'A',
                'color': 0,
                'width': -1,
                'points': [
                  [0, 0],
                ],
              },
            ],
          }),
        ),
        throwsFormatException,
      );
      expect(model.encode(), before);
    },
  );

  test('reserved-looking foreign image names are not overwritten', () {
    final source = OoxmlPackage.open(
      LocalDocumentFactory.docx(text: 'Original'),
    );
    source.addPart('word/media/document-app-ink-0.png', [9, 8, 7]);
    final prepared = prepareDrawingDocument(source.encode());
    final anchor = drawingParagraphId(
      DocxDocument(OoxmlPackage.open(prepared.bytes)).paragraphs.first,
      0,
    );
    final saved = encodeDrawingDocument((
      prepared.bytes,
      WordDrawingModel().encode(),
      [DrawingPreview(anchor, png, 0, 0, 10, 10)],
    ));
    final result = OoxmlPackage.open(saved);
    expect(result.partBytes('word/media/document-app-ink-0.png'), [9, 8, 7]);
    expect(result.partBytes('word/media/document-app-ink-0-1.png'), png);
    validateDocxBytes(saved);
  });

  test(
    'copied paragraphs get unique anchors and deleting an owner removes its ink',
    () {
      final prepared = prepareDrawingDocument(
        LocalDocumentFactory.docx(text: 'Original'),
      );
      final doc = DocxDocument(OoxmlPackage.open(prepared.bytes));
      final anchor = drawingParagraphId(doc.paragraphs.first, 0);
      doc.package.patchXml('word/document.xml', (xml) {
        final p = xml.descendants.whereType<XmlElement>().firstWhere(
          DocxDocument.isWordParagraph,
        );
        p.parent!.children.insert(0, p.copy());
      });
      ensureDrawingParagraphIds(doc.package);
      expect(
        doc.paragraphs.indexed
            .map((p) => drawingParagraphId(p.$2, p.$1))
            .toSet()
            .length,
        2,
      );
      final model = WordDrawingModel()
        ..strokes.add(
          WordDrawingStroke(
            points: [const Offset(10, 20)],
            color: Colors.red,
            strokeWidth: 3,
            paragraph: anchor,
          ),
        );
      doc.package.patchXml('word/document.xml', (xml) {
        final p = xml.descendants
            .whereType<XmlElement>()
            .where(DocxDocument.isWordParagraph)
            .firstWhere((p) => drawingParagraphId(p, 0) == anchor);
        p.parent!.children.remove(p);
      });
      final saved = encodeDrawingDocument((
        doc.package.encode(),
        model.encode(),
        [DrawingPreview(anchor, png, 0, 0, 10, 10)],
      ));
      final restored = WordDrawingModel()
        ..restore(prepareDrawingDocument(saved).ink!);
      expect(restored.strokes, isEmpty);
      validateDocxBytes(saved);
    },
  );
}

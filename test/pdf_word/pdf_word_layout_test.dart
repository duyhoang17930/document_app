import 'package:xml/xml.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/src/services/pdf_word/pdf_word_layout.dart';
import 'package:document_app/src/services/pdf_word/pdf_word_source.dart';
import 'package:document_app/src/services/pdf_word/pdf_word_model.dart';
import 'package:document_app/src/services/pdf_word/pdf_word_ocr.dart';
import 'package:document_app/src/services/pdf_word/pdf_word_writer.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/engines/docx/engine_docx.dart';

WordGlyph g(String text, double x, double y, {double width = 80}) =>
    WordGlyph(text, WordBox(x, y, width, 10));
void main() {
  test('two columns use geometric order despite shuffled paint order', () {
    final blocks = reconstructWordPage([
      g('R2.', 330, 90),
      g('L2.', 30, 90),
      g('R1.', 330, 40),
      g('L1.', 30, 40),
      g('TITLE', 30, 5, width: 550),
    ], 600);
    expect(blocks.whereType<WordParagraph>().map((p) => p.text), [
      'TITLE',
      'L1.',
      'L2.',
      'R1.',
      'R2.',
    ]);
  });
  test(
    'adjacent wrapped lines form paragraphs; hyphens and Unicode survive',
    () {
      final blocks = reconstructWordPage([
        g('Đặng Việt cross-', 30, 30, width: 180),
        g('platform 😀', 30, 44, width: 120),
      ], 600);
      expect(blocks, hasLength(1));
      expect(
        (blocks.single as WordParagraph).text,
        'Đặng Việt cross- platform 😀',
      );
    },
  );
  test('superscripts and subscripts stay in reading order with their text', () {
    final glyphs = [
      const WordGlyph('P', WordBox(28.97, 99.54, 4.57, 7.25)),
      const WordGlyph('o', WordBox(34.60, 101.25, 4.96, 5.63)),
      const WordGlyph('w', WordBox(40.21, 101.34, 7.64, 5.44)),
      const WordGlyph('e', WordBox(48.51, 101.25, 4.58, 5.63)),
      const WordGlyph('r', WordBox(54.45, 101.25, 3.13, 5.54)),
      const WordGlyph('s', WordBox(58.24, 101.25, 3.83, 5.63)),
      const WordGlyph(': ', WordBox(63.24, 101.21, 1.24, 5.71)),
      const WordGlyph('x', WordBox(67.98, 101.35, 4.93, 5.44)),
      const WordGlyph('² ', WordBox(73.33, 98.13, 2.83, 4.50)),
      const WordGlyph('+ ', WordBox(79.69, 100.75, 4.70, 4.93)),
      const WordGlyph('y', WordBox(87.52, 101.35, 5.09, 7.83)),
      const WordGlyph('₁', WordBox(92.98, 103.77, 2.03, 4.31)),
      const WordGlyph(
        '=',
        WordBox(99.27, 101.85, 4.58, 2.77),
        wordBoundary: true,
      ),
      const WordGlyph(
        'z',
        WordBox(107.42, 101.35, 3.92, 5.44),
        wordBoundary: true,
      ),
      const WordGlyph('₀', WordBox(111.92, 103.69, 3.11, 4.47)),
    ];
    final text = reconstructWordPage(
      glyphs,
      600,
    ).whereType<WordParagraph>().map((paragraph) => paragraph.text).join(' ');
    expect(text, 'Powers: x² + y₁ = z₀');
  });
  test(
    'complete ruled grid becomes editable table, aligned prose does not',
    () {
      final glyphs = [
        g('A', 40, 40, width: 10),
        g('B', 140, 40, width: 10),
        g('C', 40, 90, width: 10),
        g('D', 140, 90, width: 10),
      ];
      final rules = [
        for (final y in [30.0, 80.0, 130.0]) WordBox(30, y, 200, 0),
        for (final x in [30.0, 130.0, 230.0]) WordBox(x, 30, 0, 100),
      ];
      final blocks = reconstructWordPage(glyphs, 600, rules: rules);
      final table = blocks.whereType<WordTable>().single;
      expect(
        table.rows
            .map((r) => r.map((c) => c.map((p) => p.text).join()).toList())
            .toList(),
        [
          ['A', 'B'],
          ['C', 'D'],
        ],
      );
      final bytes = buildPdfWordDocument([
        WordPage(600, 800, PdfWordPageKind.text, blocks),
      ]);
      final xml = validatedDocxPackage(bytes).readXml('word/document.xml');
      expect(xml.findAllElements('w:tbl'), hasLength(1));
      expect(xml.findAllElements('w:tc'), hasLength(4));
      expect(reconstructWordPage(glyphs, 600).whereType<WordTable>(), isEmpty);
    },
  );
  test('merged or incomplete grid is not invented', () {
    final rules = [
      for (final y in [30.0, 80.0, 130.0]) WordBox(30, y, 200, 0),
      WordBox(30, 30, 0, 100),
      WordBox(230, 30, 0, 100),
      WordBox(130, 80, 0, 50),
    ];
    expect(
      reconstructWordPage(
        [g('merged', 50, 40)],
        600,
        rules: rules,
      ).whereType<WordTable>(),
      isEmpty,
    );
  });
  test(
    'quality accepts single valid glyph, rejects bad mapping and missing boxes',
    () {
      expect(usablePdfWordText([g('A', 10, 10)]), isTrue);
      expect(usablePdfWordText([g('\uFFFD\uE001', 10, 10)]), isFalse);
      expect(
        usablePdfWordText([const WordGlyph('A', WordBox(0, 0, 0, 0))]),
        isFalse,
      );
      expect(usablePdfWordText([]), isFalse);
    },
  );
  test('rotation transforms top-left coordinates and swaps dimensions', () {
    final b = rotatePdfWordBox(const WordBox(10, 20, 30, 40), 600, 800, 90);
    expect([b.left, b.top, b.width, b.height], [740, 10, 40, 30]);
    final back = rotatePdfWordBox(b, 800, 600, 270);
    expect([back.left, back.top, back.width, back.height], [10, 20, 30, 40]);
  });
  test('hOCR word boxes, confidence and XML errors are handled explicitly', () {
    final result = parsePdfWordHocr(
      '<html><span class="ocrx_word" title="bbox 10 20 110 60; x_wconf 44">Tiếng Việt</span></html>',
      200,
      100,
      600,
      300,
    );
    expect(result.lowConfidence, isTrue);
    expect(result.glyphs.single.text, 'Tiếng Việt');
    expect(result.glyphs.single.box.left, 30);
    expect(
      () => parsePdfWordHocr('broken', 100, 100, 600, 800),
      throwsA(isA<PdfWordFailure>()),
    );
  });
  test(
    'writer escapes text and preserves section sizes and real editable runs',
    () {
      final bytes = buildPdfWordDocument([
        WordPage(600, 800, PdfWordPageKind.text, [
          WordParagraph(const WordBox(10, 10, 200, 20), const [
            WordRun('Việt <&> 😀', bold: true, italic: true, color: 'FF0000'),
          ]),
        ]),
        const WordPage(800, 600, PdfWordPageKind.blank, []),
      ]);
      final package = validatedDocxPackage(bytes),
          xml = validatedDocxPackage(bytes).readXml('word/document.xml');
      expect(DocxDocument(package).plainText, contains('Việt <&> 😀'));
      expect(
        package
            .readXml('word/document.xml')
            .findAllElements('w:rFonts')
            .first
            .getAttribute('w:ascii'),
        'Arial',
      );
      expect(xml.findAllElements('w:sectPr'), hasLength(2));
      expect(xml.findAllElements('w:b'), hasLength(1));
      expect(
        xml.findAllElements('w:pgSz').last.getAttribute('w:orient'),
        'landscape',
      );
      expect(
        () => buildPdfWordDocument([
          const WordPage(600, 800, PdfWordPageKind.blank, []),
        ]),
        throwsA(isA<PdfWordFailure>()),
      );
    },
  );
  test(
    'math Unicode remains editable and is not silently fabricated as OMML',
    () {
      const math = 'α + β ≤ γ, x² + y₁ = √2, ℝ ∫∞ → ≠';
      expect(
        containsMathematicalSymbols([
          const WordGlyph(math, WordBox(10, 10, 240, 16)),
        ]),
        isTrue,
      );
      expect(
        looksLikeMathExpression([
          const WordGlyph('x2+y2=z2', WordBox(10, 10, 120, 16)),
        ]),
        isTrue,
      );
      expect(
        looksLikeMathExpression([
          const WordGlyph('OCR scan Việt', WordBox(10, 10, 120, 16)),
        ]),
        isFalse,
      );
      final bytes = buildPdfWordDocument([
        WordPage(600, 800, PdfWordPageKind.text, [
          WordParagraph(const WordBox(10, 10, 400, 20), const [WordRun(math)]),
        ]),
      ]);
      final package = validatedDocxPackage(bytes);
      final xml = package.readXml('word/document.xml');
      expect(DocxDocument(package).plainText, contains(math));
      expect(xml.findAllElements('m:oMath'), isEmpty);
    },
  );
}

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_document/pdf_document.dart' as pdf_document;

import 'package:document_app/engines/scan/engine_scan.dart';

final _onePixelPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
  '+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

void main() {
  test(
    'rejects a searchable layer when OCR has no real bounding boxes',
    () async {
      await expectLater(
        const SearchablePdfService().build([
          SearchablePdfPage(
            image: _onePixelPng,
            ocr: const OcrPageResult(
              pageIndex: 0,
              text: 'Plain text only',
              lines: [],
              imageWidth: 1,
              imageHeight: 1,
              hasTextGeometry: false,
            ),
          ),
        ], fontBytes: Uint8List(0)),
        throwsA(isA<FormatException>()),
      );
    },
  );

  test('rejects boxes outside the source image bounds', () async {
    await expectLater(
      const SearchablePdfService().build([
        SearchablePdfPage(
          image: _onePixelPng,
          ocr: const OcrPageResult(
            pageIndex: 0,
            text: 'Outside the image',
            lines: [
              OcrTextLine(
                text: 'Outside',
                left: 0,
                top: 0,
                width: 2,
                height: 1,
              ),
            ],
            imageWidth: 1,
            imageHeight: 1,
          ),
        ),
      ], fontBytes: Uint8List(0)),
      throwsA(isA<FormatException>()),
    );
  });

  test(
    'rejects low-confidence formula text from the searchable layer',
    () async {
      const ocr = OcrPageResult(
        pageIndex: 0,
        text: 'E = mc2',
        lines: [
          OcrTextLine(
            text: 'E',
            left: 0,
            top: 0,
            width: 1,
            height: 1,
            confidence: 100,
          ),
          OcrTextLine(
            text: '=',
            left: 0,
            top: 0,
            width: 1,
            height: 1,
            confidence: 100,
          ),
          OcrTextLine(
            text: 'mc2',
            left: 0,
            top: 0,
            width: 1,
            height: 1,
            confidence: 100,
          ),
          OcrTextLine(
            text: 'uncertain',
            left: 0,
            top: 0,
            width: 1,
            height: 1,
            confidence: 70,
          ),
        ],
        imageWidth: 1,
        imageHeight: 1,
      );
      expect(ocr.hasUsableTextGeometry, isTrue);
      expect(ocr.averageWordConfidence, greaterThan(90));
      expect(ocr.hasSufficientSearchableConfidence, isFalse);
      expect(ocr.canCreateSearchablePdf, isFalse);
      await expectLater(
        const SearchablePdfService().build([
          SearchablePdfPage(image: _onePixelPng, ocr: ocr),
        ], fontBytes: Uint8List(0)),
        throwsA(isA<FormatException>()),
      );
    },
  );

  test('rejects searchable text when any OCR confidence is unavailable', () {
    const ocr = OcrPageResult(
      pageIndex: 0,
      text: 'Text without confidence',
      lines: [
        OcrTextLine(
          text: 'Text',
          left: 0,
          top: 0,
          width: 100,
          height: 20,
          confidence: 100,
        ),
        OcrTextLine(
          text: 'without',
          left: 0,
          top: 0,
          width: 100,
          height: 20,
          confidence: 100,
        ),
        OcrTextLine(
          text: 'confidence',
          left: 0,
          top: 0,
          width: 100,
          height: 20,
        ),
      ],
      imageWidth: 100,
      imageHeight: 20,
    );
    expect(ocr.hasUsableTextGeometry, isTrue);
    expect(ocr.averageWordConfidence, isNull);
    expect(ocr.canCreateSearchablePdf, isFalse);
  });

  test(
    'searchable PDF keeps page images and exposes a real text layer',
    () async {
      final font = await File(
        'assets/fonts/NotoSans-Regular.ttf',
      ).readAsBytes();
      final pages = [
        for (var index = 0; index < 2; index++)
          SearchablePdfPage(
            image: Uint8List.fromList(_onePixelPng),
            ocr: OcrPageResult(
              pageIndex: index,
              text: index == 0
                  ? 'Hello \u0056i\u1ec7t Nam with a complete searchable line'
                  : 'T\u00e0i li\u1ec7u ngo\u1ea1i tuy\u1ebfn',
              lines: [
                OcrTextLine(
                  text: index == 0
                      ? 'Hello \u0056i\u1ec7t Nam with a complete searchable line'
                      : 'T\u00e0i li\u1ec7u ngo\u1ea1i tuy\u1ebfn',
                  left: 0,
                  top: 0,
                  width: 100,
                  height: 20,
                  confidence: 95,
                ),
              ],
              imageWidth: 100,
              imageHeight: 20,
            ),
          ),
      ];

      final output = await const SearchablePdfService().build(
        pages,
        fontBytes: Uint8List.fromList(font),
      );
      final document = pdf_document.PdfDocument.open(output);

      expect(document.pageCount, 2);
      final first = pdf_document.PdfPageElements.of(document, 0).elements;
      final second = pdf_document.PdfPageElements.of(document, 1).elements;
      expect(
        first.any(
          (element) =>
              element.kind == pdf_document.PdfElementKind.image &&
              element.imageWidth == 1 &&
              element.imageHeight == 1,
        ),
        isTrue,
      );
      final firstText = first
          .map((element) => element.text)
          .whereType<String>()
          .join();
      final secondText = second
          .map((element) => element.text)
          .whereType<String>()
          .join();
      expect(
        firstText,
        allOf(
          contains('Hello'),
          contains('Vi\u1ec7t'),
          contains('Nam'),
          contains('complete'),
          contains('searchable'),
          contains('line'),
        ),
      );
      expect(
        secondText,
        allOf(
          contains('T\u00e0i'),
          contains('li\u1ec7u'),
          contains('ngo\u1ea1i'),
          contains('tuy\u1ebfn'),
        ),
      );
    },
  );
}

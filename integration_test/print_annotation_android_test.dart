import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/src/services/word_print_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:integration_test/integration_test.dart';
import 'package:pdf_document/pdf_document.dart' as pdf_doc;
import 'package:printing/printing.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as pdf;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'PDFium renders the flattened signature at the expected source bounds',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      final sourceDocument = pdf.PdfDocument();
      final sourcePage = sourceDocument.pages.add();
      final sourcePageSize = sourcePage.size;
      sourcePage.graphics.drawString(
        'Signature print fixture',
        pdf.PdfStandardFont(pdf.PdfFontFamily.helvetica, 16),
        bounds: const Rect.fromLTWH(30, 30, 400, 40),
      );
      final sourcePdf = Uint8List.fromList(await sourceDocument.save());
      sourceDocument.dispose();

      final signature = image.Image(width: 48, height: 24);
      image.fill(signature, color: image.ColorRgb8(230, 20, 30));
      final adapter = PdfEditingMutationAdapter(sourcePdf);
      adapter.addImage(
        Uint8List.fromList(image.encodePng(signature)),
        rect: const pdf_doc.PdfRect(72, 500, 172, 550),
      );
      final signedPdf = adapter.bytes;
      final signedInspection = pdf_doc.PdfDocument.open(signedPdf);
      expect(signedInspection.page(0).annotations, hasLength(1));
      expect(signedInspection.page(0).annotations.single.subtype, 'Stamp');
      expect(signedInspection.page(0).annotations.single.isPrint, isTrue);
      expect(
        signedInspection.page(0).annotations.single.normalAppearance,
        isNotNull,
      );
      final preparedPdf = await buildWordPrintPdf(
        signedPdf,
        WordPrintSettings(),
      );
      final preparedInspection = pdf_doc.PdfDocument.open(preparedPdf);
      expect(preparedInspection.page(0).annotations, isEmpty);

      final sourceRaster = await Printing.raster(
        signedPdf,
        pages: const [0],
        dpi: 72,
      ).first.timeout(const Duration(seconds: 30));
      final preparedRaster = await Printing.raster(
        preparedPdf,
        pages: const [0],
        dpi: 72,
      ).first.timeout(const Duration(seconds: 30));
      final sourcePng = await sourceRaster.toPng();
      final preparedPng = await preparedRaster.toPng();
      final sourceImage = image.decodePng(sourcePng)!;
      final preparedImage = image.decodePng(preparedPng)!;
      final sourceBounds = _redBounds(sourceImage);
      final preparedBounds = _redBounds(preparedImage);
      final evidenceSourcePng = _whiteBackgroundPng(sourceImage);
      final evidencePreparedPng = _whiteBackgroundPng(preparedImage);

      binding.reportData ??= <String, dynamic>{};
      binding.reportData!.addAll({
        'printAnnotationSourcePng': base64Encode(evidenceSourcePng),
        'printAnnotationPreparedPng': base64Encode(evidencePreparedPng),
        'printAnnotationPixelMetrics': {
          'source': sourceBounds == null ? null : _boundsJson(sourceBounds),
          'prepared': preparedBounds == null
              ? null
              : _boundsJson(preparedBounds),
          'renderer': 'printing.raster / PDFium Android',
        },
      });
      expect(preparedBounds, isNotNull);
      expect(preparedBounds!.pixelCount, greaterThan(100));

      final sheet = WordPrintSettings().sheetSize;
      final fit = math.min(
        sheet.width / sourcePageSize.width,
        sheet.height / sourcePageSize.height,
      );
      final pageScaleX = preparedImage.width / sheet.width;
      final pageScaleY = preparedImage.height / sheet.height;
      const signatureRect = pdf_doc.PdfRect(72, 500, 172, 550);
      final expectedLeft =
          (sheet.width - sourcePageSize.width * fit) / 2 * pageScaleX +
          signatureRect.left * fit * pageScaleX;
      final expectedTop =
          (sheet.height - sourcePageSize.height * fit) / 2 * pageScaleY +
          (sourcePageSize.height - signatureRect.top) * fit * pageScaleY;
      final expectedWidth = signatureRect.width * fit * pageScaleX;
      final expectedHeight = signatureRect.height * fit * pageScaleY;
      expect(
        preparedBounds.left,
        closeTo(expectedLeft, 1.5),
        reason: 'The flattened stamp must remain at its source X position.',
      );
      expect(
        preparedBounds.top,
        closeTo(expectedTop, 1.5),
        reason: 'The flattened stamp must remain at its source Y position.',
      );
      expect(preparedBounds.width, closeTo(expectedWidth, 1.5));
      expect(preparedBounds.height, closeTo(expectedHeight, 1.5));
      expect(
        preparedBounds.pixelCount,
        closeTo(
          expectedWidth * expectedHeight,
          expectedWidth * expectedHeight * .04,
        ),
        reason: 'The stamp must not be clipped or unexpectedly repeated.',
      );

      final rotatedSource = pdf_doc.PdfDocument.open(signedPdf);
      final rotatedEditor = pdf_doc.PdfEditor(rotatedSource);
      rotatedEditor.rotatePages([0], 90);
      final rotatedPreparedPdf = await buildWordPrintPdf(
        Uint8List.fromList(rotatedEditor.save()),
        WordPrintSettings(),
      );
      final rotatedRaster = await Printing.raster(
        rotatedPreparedPdf,
        pages: const [0],
        dpi: 72,
      ).first.timeout(const Duration(seconds: 30));
      final rotatedImage = image.decodePng(await rotatedRaster.toPng())!;
      final rotatedBounds = _redBounds(rotatedImage);
      expect(rotatedBounds, isNotNull);
      const pageWidth = 595.27559;
      const pageHeight = 841.88976;
      const rotationFit = pageWidth / pageHeight;
      final rotationScaleX = rotatedImage.width / pageWidth;
      final rotationScaleY = rotatedImage.height / pageHeight;
      final rotatedSheetCenterX = pageWidth / 2;
      final rotatedSheetCenterY = pageHeight / 2;
      final sourceCenterX = sourcePageSize.width / 2;
      final sourceCenterY = sourcePageSize.height / 2;
      final expectedRotatedLeft =
          (rotatedSheetCenterX +
                  ((signatureRect.bottom + signatureRect.top) / 2 -
                          sourceCenterY) *
                      rotationFit) *
              rotationScaleX -
          signatureRect.height * rotationFit * rotationScaleX / 2;
      final expectedRotatedTop =
          (pageHeight -
                  (rotatedSheetCenterY -
                      ((signatureRect.left + signatureRect.right) / 2 -
                              sourceCenterX) *
                          rotationFit)) *
              rotationScaleY -
          signatureRect.width * rotationFit * rotationScaleY / 2;
      expect(rotatedBounds!.left, closeTo(expectedRotatedLeft, 3));
      expect(rotatedBounds.top, closeTo(expectedRotatedTop, 3));
      expect(
        rotatedBounds.width,
        closeTo(signatureRect.height * rotationFit * rotationScaleX, 3),
      );
      expect(
        rotatedBounds.height,
        closeTo(signatureRect.width * rotationFit * rotationScaleY, 3),
      );
      binding.reportData!.addAll({
        'printAnnotationRotatedPixelMetrics': {
          'bounds': _boundsJson(rotatedBounds),
          'expected': {
            'left': expectedRotatedLeft,
            'top': expectedRotatedTop,
            'width': signatureRect.height * rotationFit * rotationScaleX,
            'height': signatureRect.width * rotationFit * rotationScaleY,
          },
          'pagePixels': {
            'width': rotatedImage.width,
            'height': rotatedImage.height,
          },
        },
      });
      binding.reportData!.addAll({
        'printAnnotationRotatedPng': base64Encode(
          _whiteBackgroundPng(rotatedImage),
        ),
      });

      final check = pdf.PdfDocument(inputBytes: preparedPdf);
      try {
        expect(check.pages.count, 1);
        expect(
          pdf.PdfTextExtractor(check).extractText(),
          contains('Signature print fixture'),
        );
      } finally {
        check.dispose();
      }
    },
  );

  testWidgets(
    'saved signature keeps its aspect through print raster on all page rotations',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      final sourceDocument = pdf.PdfDocument();
      final sourcePage = sourceDocument.pages.add();
      sourcePage.graphics.drawString(
        'Rotated signature print fixture',
        pdf.PdfStandardFont(pdf.PdfFontFamily.helvetica, 16),
        bounds: const Rect.fromLTWH(30, 30, 400, 40),
      );
      final sourcePdf = Uint8List.fromList(await sourceDocument.save());
      sourceDocument.dispose();
      final sourceSnapshot = Uint8List.fromList(sourcePdf);
      final signature = _transparentWideSignature();
      final metrics = <Map<String, Object?>>[];
      final screenshots = <String, String>{};

      for (final rotation in [0, 90, 180, 270]) {
        final source = pdf_doc.PdfDocument.open(sourcePdf);
        final editor = pdf_doc.PdfEditor(source);
        if (rotation != 0) editor.rotatePages([0], rotation);
        final rotatedSource = Uint8List.fromList(editor.save());
        final adapter = PdfEditingMutationAdapter(rotatedSource);
        expect(
          adapter.addSignatureImage(
            signature,
            rect: const pdf_doc.PdfRect(72, 450, 272, 650),
          ),
          isTrue,
        );
        final savedPdf = adapter.bytes;
        final savedInspection = pdf_doc.PdfDocument.open(savedPdf);
        final savedSignature = savedInspection.page(0).annotations.single;
        expect(savedInspection.page(0).rotation, rotation);
        expect(savedSignature.isImageStamp, isTrue);
        expect(
          savedSignature.rect.width / savedSignature.rect.height,
          closeTo(4, .001),
        );
        expect(savedSignature.rect.width, closeTo(200, .001));
        expect(savedSignature.rect.height, closeTo(50, .001));
        expect(savedSignature.normalAppearance, isNotNull);

        final preparedPdf = await buildWordPrintPdf(
          savedPdf,
          WordPrintSettings(),
        );
        expect(
          pdf_doc.PdfDocument.open(preparedPdf).page(0).annotations,
          isEmpty,
        );
        final raster = await Printing.raster(
          preparedPdf,
          pages: const [0],
          dpi: 72,
        ).first.timeout(const Duration(seconds: 30));
        final rendered = image.decodePng(await raster.toPng())!;
        final bounds = _redBounds(rendered);
        expect(bounds, isNotNull, reason: 'rotation=$rotation');
        final inkAspect = bounds!.width / bounds.height;
        final expectedInkAspect = rotation % 180 == 0 ? 198 / 48 : 48 / 198;
        expect(
          inkAspect,
          closeTo(expectedInkAspect, .1),
          reason:
              'The page transform must preserve the signature ratio under page rotation; rotation=$rotation',
        );
        expect(bounds.pixelCount, greaterThan(100));
        expect(sourcePdf, sourceSnapshot);
        expect(String.fromCharCodes(preparedPdf), contains('/SMask'));
        screenshots['rotation-$rotation'] = base64Encode(
          _whiteBackgroundPng(rendered),
        );
        metrics.add({
          'rotation': rotation,
          'annotationRect': {
            'left': savedSignature.rect.left,
            'bottom': savedSignature.rect.bottom,
            'right': savedSignature.rect.right,
            'top': savedSignature.rect.top,
          },
          'renderedInk': _boundsJson(bounds),
          'inkAspect': inkAspect,
          'pagePixels': {'width': rendered.width, 'height': rendered.height},
          'renderer': 'printing.raster / PDFium Android',
        });
      }
      binding.reportData ??= <String, dynamic>{};
      binding.reportData!['signatureAspectRotationMetrics'] = metrics;
      binding.reportData!['signatureAspectRotationPngs'] = screenshots;
    },
  );
}

Uint8List _transparentWideSignature() {
  final pixels = image.Image(width: 200, height: 50, numChannels: 4);
  image.fill(pixels, color: image.ColorRgba8(0, 0, 0, 0));
  image.fillRect(
    pixels,
    x1: 1,
    y1: 1,
    x2: 198,
    y2: 48,
    color: image.ColorRgba8(230, 20, 30, 255),
  );
  return Uint8List.fromList(image.encodePng(pixels));
}

Uint8List _whiteBackgroundPng(image.Image source) {
  final background = image.Image(width: source.width, height: source.height);
  image.fill(background, color: image.ColorRgb8(255, 255, 255));
  image.compositeImage(background, source);
  return Uint8List.fromList(image.encodePng(background));
}

({
  int left,
  int top,
  int width,
  int height,
  int pixelCount,
  int right,
  int bottom,
})?
_redBounds(image.Image source) {
  var left = source.width;
  var top = source.height;
  var right = -1;
  var bottom = -1;
  var pixelCount = 0;
  for (var y = 0; y < source.height; y++) {
    for (var x = 0; x < source.width; x++) {
      final pixel = source.getPixel(x, y);
      if (pixel.r >= 180 && pixel.g <= 70 && pixel.b <= 80) {
        left = x < left ? x : left;
        top = y < top ? y : top;
        right = x > right ? x : right;
        bottom = y > bottom ? y : bottom;
        pixelCount++;
      }
    }
  }
  if (pixelCount == 0) return null;
  return (
    left: left,
    top: top,
    width: right - left + 1,
    height: bottom - top + 1,
    pixelCount: pixelCount,
    right: right,
    bottom: bottom,
  );
}

Map<String, int> _boundsJson(
  ({
    int left,
    int top,
    int width,
    int height,
    int pixelCount,
    int right,
    int bottom,
  })
  bounds,
) => {
  'left': bounds.left,
  'top': bounds.top,
  'width': bounds.width,
  'height': bounds.height,
  'pixelCount': bounds.pixelCount,
  'right': bounds.right,
  'bottom': bounds.bottom,
};

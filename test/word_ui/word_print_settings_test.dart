import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/src/services/word_print_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:pdf_document/pdf_document.dart' as pdf_doc;
import 'package:syncfusion_flutter_pdf/pdf.dart' as pdf;

Uint8List _signaturePng() {
  final pixels = image.Image(width: 24, height: 12);
  image.fill(pixels, color: image.ColorRgb8(230, 20, 30));
  return Uint8List.fromList(image.encodePng(pixels));
}

Uint8List _transparentWideSignaturePng() {
  final pixels = image.Image(width: 200, height: 50, numChannels: 4);
  image.fill(pixels, color: image.ColorRgba8(0, 0, 0, 0));
  image.fillRect(
    pixels,
    x1: 10,
    y1: 15,
    x2: 189,
    y2: 34,
    color: image.ColorRgba8(230, 20, 30, 255),
  );
  return Uint8List.fromList(image.encodePng(pixels));
}

Future<Uint8List> printFixture({int count = 5}) async {
  final doc = pdf.PdfDocument();
  for (var p = 1; p <= count; p++) {
    final page = doc.pages.add();
    page.graphics.drawString(
      'Source page $p',
      pdf.PdfStandardFont(pdf.PdfFontFamily.helvetica, 16),
      bounds: const Rect.fromLTWH(25, 25, 200, 40),
    );
    page.graphics.drawRectangle(
      brush: pdf.PdfBrushes.blue,
      bounds: const Rect.fromLTWH(20, 80, 80, 60),
    );
  }
  final bytes = Uint8List.fromList(await doc.save());
  doc.dispose();
  return bytes;
}

void main() {
  test(
    'range, deselection, copies and n-up preserve the selected content and paper dimensions',
    () async {
      final input = await printFixture();
      final original = Uint8List.fromList(input);
      final settings = WordPrintSettings()
        ..allPages = false
        ..firstPage = 2
        ..lastPage = 5
        ..copies = 2
        ..pagesPerSheet = 2
        ..landscape = true
        ..paper = WordPrintPaper.letter
        ..border = WordPrintBorder.doubleThin;
      settings.excluded.add(3);
      final output = pdf.PdfDocument(
        inputBytes: await buildWordPrintPdf(input, settings),
      );
      expect(output.pages.count, 4);
      for (var p = 0; p < 4; p++) {
        expect(output.pages[p].size.width, closeTo(792, 1));
        expect(output.pages[p].size.height, closeTo(612, 1));
      }
      final text = pdf.PdfTextExtractor(output).extractText();
      expect('Source page 2'.allMatches(text).length, 2);
      expect('Source page 4'.allMatches(text).length, 2);
      expect('Source page 5'.allMatches(text).length, 2);
      expect(text, isNot(contains('Source page 1')));
      expect(text, isNot(contains('Source page 3')));
      expect(input, original);
      output.dispose();
    },
  );

  test(
    'booklet pads and orders facing pages; landscape flip and scale remain valid PDF',
    () async {
      final input = await printFixture();
      final settings = WordPrintSettings()..booklet = true;
      final output = pdf.PdfDocument(
        inputBytes: await buildWordPrintPdf(input, settings),
      );
      expect(output.pages.count, 4);
      final extractor = pdf.PdfTextExtractor(output);
      final first = extractor.extractText(startPageIndex: 0, endPageIndex: 0);
      expect(first, contains('Source page 1'));
      final second = extractor.extractText(startPageIndex: 1, endPageIndex: 1);
      expect(second, contains('Source page 2'));
      final third = extractor.extractText(startPageIndex: 2, endPageIndex: 2);
      expect(third, contains('Source page 3'));
      final fourth = extractor.extractText(startPageIndex: 3, endPageIndex: 3);
      expect(fourth, contains('Source page 4'));
      expect(fourth, contains('Source page 5'));
      output.dispose();
      settings
        ..booklet = false
        ..landscape = true
        ..flip = true
        ..scale = 85;
      final rotated = pdf.PdfDocument(
        inputBytes: await buildWordPrintPdf(input, settings),
      );
      expect(rotated.pages.count, 5);
      expect(
        rotated.pages[0].size.width,
        greaterThan(rotated.pages[0].size.height),
      );
      expect(
        pdf.PdfTextExtractor(rotated).extractText(),
        contains('Source page 1'),
      );
      rotated.dispose();
    },
  );

  test('empty selection cannot produce a print job', () async {
    final settings = WordPrintSettings();
    settings.excluded.addAll([1, 2, 3, 4, 5]);
    await expectLater(
      buildWordPrintPdf(await printFixture(), settings),
      throwsFormatException,
    );
  });

  test(
    'print preparation flattens printable image signatures on a copy',
    () async {
      final source = await printFixture(count: 1);
      final adapter = PdfEditingMutationAdapter(source);
      adapter.addImage(
        _signaturePng(),
        rect: const pdf_doc.PdfRect(72, 500, 172, 550),
      );
      final signedBytes = adapter.bytes;
      final original = Uint8List.fromList(signedBytes);
      final sourceDocument = pdf_doc.PdfDocument.open(signedBytes);
      expect(sourceDocument.page(0).annotations.single.subtype, 'Stamp');
      expect(sourceDocument.page(0).annotations.single.isPrint, isTrue);

      final outputBytes = await buildWordPrintPdf(
        signedBytes,
        WordPrintSettings(),
      );

      expect(signedBytes, original);
      final outputDocument = pdf_doc.PdfDocument.open(outputBytes);
      expect(outputDocument.pageCount, 1);
      expect(outputDocument.page(0).annotations, isEmpty);
      final extracted = pdf.PdfDocument(inputBytes: outputBytes);
      try {
        expect(
          pdf.PdfTextExtractor(extracted).extractText(),
          contains('Source page 1'),
        );
      } finally {
        extracted.dispose();
      }
      expect(
        String.fromCharCodes(outputBytes),
        contains('/Subtype /Image'),
        reason:
            'The flattened stamp appearance must retain its embedded image.',
      );
    },
  );

  test(
    'print preparation preserves fitted signature geometry, alpha and source bytes',
    () async {
      final source = await printFixture(count: 1);
      final sourceSnapshot = Uint8List.fromList(source);
      final adapter = PdfEditingMutationAdapter(source);
      expect(
        adapter.addSignatureImage(
          _transparentWideSignaturePng(),
          rect: const pdf_doc.PdfRect(72, 500, 172, 600),
        ),
        isTrue,
      );
      final signedBytes = adapter.bytes;
      final signedDocument = pdf_doc.PdfDocument.open(signedBytes);
      expect(signedDocument.page(0).annotations, hasLength(1));
      final signature = signedDocument.page(0).annotations.single;
      expect(signature.name, startsWith('document-app-signature-'));
      expect(signature.rect.width, closeTo(100, .001));
      expect(signature.rect.height, closeTo(25, .001));
      expect(signature.normalAppearance, isNotNull);

      final directory = await Directory.systemTemp.createTemp(
        'pdf-signature-print',
      );
      addTearDown(() => directory.delete(recursive: true));
      final target = File(
        '${directory.path}${Platform.pathSeparator}saved-signature.pdf',
      );
      await const PdfBinarySaveService().save(signedBytes, target);
      final savedBytes = await target.readAsBytes();
      final reopened = pdf_doc.PdfDocument.open(savedBytes);
      expect(reopened.page(0).annotations, hasLength(1));
      expect(
        reopened.page(0).annotations.single.rect.width /
            reopened.page(0).annotations.single.rect.height,
        closeTo(4, .001),
      );

      final preparedBytes = await buildWordPrintPdf(
        savedBytes,
        WordPrintSettings(),
      );
      final prepared = pdf_doc.PdfDocument.open(preparedBytes);
      expect(prepared.page(0).annotations, isEmpty);
      expect(String.fromCharCodes(preparedBytes), contains('/SMask'));
      final extracted = pdf.PdfDocument(inputBytes: preparedBytes);
      try {
        expect(
          pdf.PdfTextExtractor(extracted).extractText(),
          contains('Source page 1'),
        );
      } finally {
        extracted.dispose();
      }
      expect(source, sourceSnapshot);
      expect(savedBytes, isNot(source));
    },
  );

  test(
    'print preparation flattens image, ink, markup, free-text, and text-stamp appearances',
    () async {
      final adapter = PdfEditingMutationAdapter(await printFixture(count: 1));
      adapter.addImage(
        _signaturePng(),
        rect: const pdf_doc.PdfRect(72, 500, 172, 550),
      );
      adapter.addInk(rect: const pdf_doc.PdfRect(190, 500, 290, 550));
      adapter.addMarkup(
        PdfMarkupKind.highlight,
        rect: const pdf_doc.PdfRect(310, 500, 410, 530),
      );
      adapter.addFreeText(
        'Printed note',
        rect: const pdf_doc.PdfRect(72, 430, 220, 470),
      );
      adapter.addStamp(
        'APPROVED',
        rect: const pdf_doc.PdfRect(240, 430, 380, 470),
      );
      final source = pdf_doc.PdfDocument.open(adapter.bytes);
      expect(source.page(0).annotations, hasLength(5));
      expect(
        source.page(0).annotations.every((annotation) => annotation.isPrint),
        isTrue,
      );
      expect(
        source
            .page(0)
            .annotations
            .every((annotation) => annotation.normalAppearance != null),
        isTrue,
      );

      final output = pdf_doc.PdfDocument.open(
        await buildWordPrintPdf(adapter.bytes, WordPrintSettings()),
      );

      expect(output.page(0).annotations, isEmpty);
    },
  );

  test(
    'non-printable annotation is omitted from prepared print output',
    () async {
      final adapter = PdfEditingMutationAdapter(await printFixture(count: 1));
      adapter.addImage(
        _signaturePng(),
        rect: const pdf_doc.PdfRect(72, 500, 172, 550),
      );
      final signed = pdf_doc.PdfDocument.open(adapter.bytes);
      final editor = pdf_doc.PdfEditor(signed);
      final annotation = signed.page(0).annotations.single;
      editor.setAnnotationFlags(0, annotation, annotation.flags & ~4);
      final nonPrintableBytes = editor.save();

      final outputBytes = await buildWordPrintPdf(
        nonPrintableBytes,
        WordPrintSettings(),
      );
      final output = pdf_doc.PdfDocument.open(outputBytes);

      expect(output.page(0).annotations, isEmpty);
      expect(
        String.fromCharCodes(outputBytes),
        isNot(contains('/Subtype /Image')),
      );
    },
  );

  test(
    'printable NoView signature is unhidden on the print copy and flattened',
    () async {
      final adapter = PdfEditingMutationAdapter(await printFixture(count: 1));
      adapter.addImage(
        _signaturePng(),
        rect: const pdf_doc.PdfRect(72, 500, 172, 550),
      );
      final source = pdf_doc.PdfDocument.open(adapter.bytes);
      final editor = pdf_doc.PdfEditor(source);
      final annotation = source.page(0).annotations.single;
      editor.setAnnotationFlags(0, annotation, annotation.flags | 32);
      final noViewBytes = editor.save();
      expect(
        pdf_doc.PdfDocument.open(
          noViewBytes,
        ).page(0).annotations.single.isNoView,
        isTrue,
      );

      final outputBytes = await buildWordPrintPdf(
        noViewBytes,
        WordPrintSettings(),
      );
      final output = pdf_doc.PdfDocument.open(outputBytes);

      expect(output.page(0).annotations, isEmpty);
      expect(String.fromCharCodes(outputBytes), contains('/Subtype /Image'));
    },
  );
}

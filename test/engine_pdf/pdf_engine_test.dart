import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/src/services/signature_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_cos/pdf_cos.dart' as cos;
import 'package:pdf_document/pdf_document.dart' as pdf_doc;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf_pdf;

const _onePixelPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
    '+A8AAQUBAScY42YAAAAASUVORK5CYII=';

Uint8List _signaturePng(int width, int height, {bool transparent = false}) {
  final pixels = image.Image(width: width, height: height, numChannels: 4);
  image.fill(
    pixels,
    color: transparent
        ? image.ColorRgba8(0, 0, 0, 0)
        : image.ColorRgba8(230, 20, 30, 255),
  );
  if (transparent) {
    image.fillRect(
      pixels,
      x1: width ~/ 10,
      y1: height ~/ 3,
      x2: width - width ~/ 10 - 1,
      y2: height - height ~/ 3 - 1,
      color: image.ColorRgba8(230, 20, 30, 255),
    );
  }
  return Uint8List.fromList(image.encodePng(pixels));
}

void main() {
  test('creates a valid PDF byte stream for a blank document', () async {
    final service = const DefaultPdfExportService();
    final bytes = await service.createBlankDocument(title: 'Synthetic test');

    expect(bytes, isA<Uint8List>());
    expect(bytes.length, greaterThan(100));
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });

  test(
    'opens only local PDF sources and preserves the selected path',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'document-app-pdf',
      );
      addTearDown(() => directory.delete(recursive: true));
      final path = '${directory.path}${Platform.pathSeparator}sample.pdf';
      final bytes = await const DefaultPdfExportService().createBlankDocument(
        title: 'Synthetic test',
      );
      await File(path).writeAsBytes(bytes);
      final source = await const PdfEngine().open(Uri.file(path));
      addTearDown(source.dispose);

      expect(source.path, path);
      expect(source.bytes, bytes);
    },
  );

  test('PDF adapter mutates bytes and supports undo/redo', () async {
    final bytes = await const DefaultPdfExportService().createBlankDocument(
      title: 'Editable test',
    );
    final source = PdfSource('memory.pdf', bytes);
    addTearDown(source.dispose);
    final adapter = source.adapter;

    expect(
      adapter.supportedCapabilities,
      containsAll(<PdfMutationCapability>[
        PdfMutationCapability.textAnnotation,
        PdfMutationCapability.inkAnnotation,
        PdfMutationCapability.highlightAnnotation,
        PdfMutationCapability.redaction,
      ]),
    );
    adapter.addFreeText('Adapter text');
    adapter.addNote('Adapter note');
    adapter.addInk();
    adapter.addMarkup(PdfMarkupKind.highlight);
    adapter.addMarkup(PdfMarkupKind.underline);
    adapter.addMarkup(PdfMarkupKind.strikeOut);
    adapter.addLink('https://example.com');
    adapter.addStamp('APPROVED');
    expect(source.isModified, isTrue);
    expect(source.bytes.length, greaterThan(bytes.length));

    while (adapter.canUndo) {
      adapter.undo();
    }
    expect(source.isModified, isFalse);
    adapter.redo();
    expect(source.isModified, isTrue);
  });

  test('all supported annotations survive binary save and reopen', () async {
    final source = PdfSource(
      'memory.pdf',
      await const DefaultPdfExportService().createBlankDocument(
        title: 'Annotation fixture',
      ),
    );
    addTearDown(source.dispose);
    final adapter = source.adapter;
    final image = Uint8List.fromList(base64Decode(_onePixelPng));

    adapter.addFreeText('Text', rect: const pdf_doc.PdfRect(50, 720, 180, 760));
    adapter.addNote('Note', rect: const pdf_doc.PdfRect(200, 720, 230, 750));
    adapter.addInk(rect: const pdf_doc.PdfRect(50, 650, 180, 690));
    adapter.addMarkup(
      PdfMarkupKind.highlight,
      rect: const pdf_doc.PdfRect(50, 600, 180, 620),
    );
    adapter.addMarkup(
      PdfMarkupKind.underline,
      rect: const pdf_doc.PdfRect(200, 600, 330, 620),
    );
    adapter.addMarkup(
      PdfMarkupKind.strikeOut,
      rect: const pdf_doc.PdfRect(350, 600, 480, 620),
    );
    adapter.addLink(
      'https://example.com',
      rect: const pdf_doc.PdfRect(50, 550, 180, 570),
    );
    adapter.addStamp(
      'APPROVED',
      rect: const pdf_doc.PdfRect(200, 540, 360, 580),
    );
    adapter.addImage(image, rect: const pdf_doc.PdfRect(50, 480, 100, 530));
    adapter.addAttachment(
      fileName: 'evidence.txt',
      data: Uint8List.fromList('offline attachment'.codeUnits),
      rect: const pdf_doc.PdfRect(120, 480, 150, 510),
    );

    final directory = await Directory.systemTemp.createTemp('pdf-save');
    addTearDown(() => directory.delete(recursive: true));
    final target = File('${directory.path}${Platform.pathSeparator}edited.pdf');
    await const PdfBinarySaveService().save(source.bytes, target);

    final reopened = pdf_doc.PdfDocument.open(await target.readAsBytes());
    final types = reopened
        .page(0)
        .annotations
        .map((annotation) => annotation.subtype)
        .toList();
    expect(
      types,
      containsAll(<String>[
        'FreeText',
        'Text',
        'Ink',
        'Highlight',
        'Underline',
        'StrikeOut',
        'Link',
        'Stamp',
        'FileAttachment',
      ]),
    );
    expect(types.where((type) => type == 'Stamp'), hasLength(2));
  });

  test(
    'signature placement and repeated resize preserve aspect and center',
    () async {
      final bytes = await const DefaultPdfExportService().createBlankDocument(
        title: 'Signature fixture',
      );
      final adapter = PdfEditingMutationAdapter(bytes);
      final signatureBytes = _signaturePng(200, 50, transparent: true);
      expect(
        adapter.addSignatureImage(
          signatureBytes,
          rect: const pdf_doc.PdfRect(72, 500, 172, 600),
        ),
        isTrue,
      );
      final before = adapter.selectedAnnotationRect!;
      expect(before.width, closeTo(100, 0.001));
      expect(before.height, closeTo(25, 0.001));
      expect((before.left + before.right) / 2, closeTo(122, 0.001));
      expect((before.bottom + before.top) / 2, closeTo(550, 0.001));
      expect(adapter.moveSelected(dx: 20, dy: 10), isTrue);
      expect(adapter.resizeSelected(width: 180, height: 70), isTrue);
      var resized = adapter.selectedAnnotationRect!;
      expect(resized.width, closeTo(180, 0.001));
      expect(resized.height, closeTo(45, 0.001));
      expect((resized.left + resized.right) / 2, closeTo(142, 0.001));
      expect((resized.bottom + resized.top) / 2, closeTo(560, 0.001));
      expect(adapter.resizeSelected(width: 60, height: 40), isTrue);
      resized = adapter.selectedAnnotationRect!;
      expect(resized.width, closeTo(60, 0.001));
      expect(resized.height, closeTo(15, 0.001));
      expect((resized.left + resized.right) / 2, closeTo(142, 0.001));
      expect((resized.bottom + resized.top) / 2, closeTo(560, 0.001));

      final directory = await Directory.systemTemp.createTemp('pdf-signature');
      addTearDown(() => directory.delete(recursive: true));
      final target = File(
        '${directory.path}${Platform.pathSeparator}signed.pdf',
      );
      await const PdfBinarySaveService().save(adapter.bytes, target);
      final savedBytes = await target.readAsBytes();
      final reopened = pdf_doc.PdfDocument.open(savedBytes);
      final signature = reopened.page(0).annotations.single;
      expect(signature.subtype, 'Stamp');
      expect(signature.isImageStamp, isTrue);
      expect(signature.name, startsWith('document-app-signature-'));
      expect(signature.normalAppearance, isNotNull);
      expect(signature.rect.width / signature.rect.height, closeTo(4, 0.001));
      expect(String.fromCharCodes(savedBytes), contains('/SMask'));
      final secondTarget = File(
        '${directory.path}${Platform.pathSeparator}signed-again.pdf',
      );
      await const PdfBinarySaveService().save(savedBytes, secondTarget);
      final reopenedAgain = pdf_doc.PdfDocument.open(
        await secondTarget.readAsBytes(),
      );
      expect(reopenedAgain.page(0).annotations, hasLength(1));
      expect(
        reopenedAgain.page(0).annotations.single.rect.width /
            reopenedAgain.page(0).annotations.single.rect.height,
        closeTo(4, .001),
      );
    },
  );

  test(
    'signature image aspect fits wide, tall, square, tiny and large bounds',
    () async {
      final bytes = await const DefaultPdfExportService().createBlankDocument(
        title: 'Signature ratios',
      );
      final cases = <({int width, int height, pdf_doc.PdfRect bounds})>[
        (
          width: 200,
          height: 50,
          bounds: const pdf_doc.PdfRect(100, 500, 200, 600),
        ),
        (
          width: 50,
          height: 200,
          bounds: const pdf_doc.PdfRect(100, 500, 200, 600),
        ),
        (
          width: 100,
          height: 100,
          bounds: const pdf_doc.PdfRect(100, 500, 200, 600),
        ),
        (
          width: 200,
          height: 50,
          bounds: const pdf_doc.PdfRect(100, 500, 102, 502),
        ),
        (
          width: 200,
          height: 50,
          bounds: const pdf_doc.PdfRect(100, 500, 400, 700),
        ),
      ];
      for (final value in cases) {
        final adapter = PdfEditingMutationAdapter(bytes);
        expect(
          adapter.addSignatureImage(
            _signaturePng(value.width, value.height),
            rect: value.bounds,
          ),
          isTrue,
        );
        final placed = adapter.selectedAnnotationRect!;
        expect(
          placed.width / placed.height,
          closeTo(value.width / value.height, .001),
        );
        expect(placed.left, greaterThanOrEqualTo(value.bounds.left));
        expect(placed.right, lessThanOrEqualTo(value.bounds.right));
        expect(placed.bottom, greaterThanOrEqualTo(value.bounds.bottom));
        expect(placed.top, lessThanOrEqualTo(value.bounds.top));
        expect(
          (placed.left + placed.right) / 2,
          closeTo((value.bounds.left + value.bounds.right) / 2, .001),
        );
        expect(
          (placed.bottom + placed.top) / 2,
          closeTo((value.bounds.bottom + value.bounds.top) / 2, .001),
        );
      }
      final defaultAdapter = PdfEditingMutationAdapter(bytes);
      expect(defaultAdapter.addSignatureImage(_signaturePng(200, 50)), isTrue);
      expect(
        defaultAdapter.selectedAnnotationRect!.width /
            defaultAdapter.selectedAnnotationRect!.height,
        closeTo(4, .001),
      );
    },
  );

  test(
    'invalid signature bytes and placement bounds do not mutate the PDF',
    () async {
      final bytes = await const DefaultPdfExportService().createBlankDocument(
        title: 'Invalid signature bounds',
      );
      final invalidBounds = <pdf_doc.PdfRect>[
        const pdf_doc.PdfRect(72, 500, 72, 550),
        const pdf_doc.PdfRect(72, 550, 172, 500),
        pdf_doc.PdfRect(double.nan, 500, 172, 550),
        pdf_doc.PdfRect(72, 500, double.infinity, 550),
        const pdf_doc.PdfRect(-10, 500, 20, 550),
      ];
      for (final bounds in invalidBounds) {
        final adapter = PdfEditingMutationAdapter(bytes);
        expect(
          adapter.addSignatureImage(_signaturePng(200, 50), rect: bounds),
          isFalse,
        );
        expect(adapter.bytes, bytes);
        expect(
          pdf_doc.PdfDocument.open(adapter.bytes).page(0).annotations,
          isEmpty,
        );
      }
      final malformed = PdfEditingMutationAdapter(bytes);
      expect(
        malformed.addSignatureImage(Uint8List.fromList([1, 2, 3])),
        isFalse,
      );
      expect(malformed.bytes, bytes);
      final invalidSelection = PdfEditingMutationAdapter(bytes)
        ..selectPlacement(0, const pdf_doc.PdfRect(-20, 10, -10, 20));
      expect(
        invalidSelection.addSignatureImage(_signaturePng(20, 10)),
        isFalse,
      );
      expect(invalidSelection.bytes, bytes);

      for (final size in [
        (width: 0.0, height: 40.0),
        (width: -10.0, height: 40.0),
        (width: double.nan, height: 40.0),
        (width: 40.0, height: double.infinity),
      ]) {
        final adapter = PdfEditingMutationAdapter(bytes);
        adapter.addSignatureImage(
          _signaturePng(200, 50),
          rect: const pdf_doc.PdfRect(72, 500, 172, 550),
        );
        final beforeResize = adapter.bytes;
        expect(
          adapter.resizeSelected(width: size.width, height: size.height),
          isFalse,
        );
        expect(adapter.bytes, beforeResize);
      }
    },
  );

  test(
    'generic image annotations keep their existing stretch behavior',
    () async {
      final bytes = await const DefaultPdfExportService().createBlankDocument(
        title: 'Generic image stretch',
      );
      final adapter = PdfEditingMutationAdapter(bytes);
      adapter.addImage(
        Uint8List.fromList(base64Decode(_onePixelPng)),
        rect: const pdf_doc.PdfRect(72, 500, 172, 550),
      );
      expect(adapter.selectedAnnotationRect!.width, 100);
      expect(adapter.selectedAnnotationRect!.height, 50);
      expect(adapter.resizeSelected(width: 180, height: 70), isTrue);
      expect(adapter.selectedAnnotationRect!.width, 180);
      expect(adapter.selectedAnnotationRect!.height, 70);
    },
  );

  test(
    'signature placement remains valid on pages rotated 0, 90, 180 and 270',
    () async {
      final base = await const DefaultPdfExportService().createBlankDocument(
        title: 'Rotated signature placement',
      );
      for (final rotation in [0, 90, 180, 270]) {
        final document = pdf_doc.PdfDocument.open(base);
        final editor = pdf_doc.PdfEditor(document);
        final page = document.page(0);
        final media = page.mediaBox;
        page.dict['CropBox'] = cos.CosArray([
          cos.CosReal(media.left + 20),
          cos.CosReal(media.bottom + 30),
          cos.CosReal(media.right - 20),
          cos.CosReal(media.top - 30),
        ]);
        if (rotation == 0) {
          editor
            ..rotatePages([0], 90)
            ..rotatePages([0], 270);
        } else {
          editor.rotatePages([0], rotation);
        }
        final rotatedBytes = Uint8List.fromList(editor.save());
        final adapter = PdfEditingMutationAdapter(rotatedBytes);
        final crop = adapter.pageCropBox();
        expect(crop.left, closeTo(media.left + 20, .001));
        expect(crop.bottom, closeTo(media.bottom + 30, .001));
        expect(crop.right, closeTo(media.right - 20, .001));
        expect(crop.top, closeTo(media.top - 30, .001));
        expect(
          adapter.addSignatureImage(
            _signaturePng(200, 50),
            rect: pdf_doc.PdfRect(
              crop.left + 40,
              crop.bottom + 100,
              crop.left + 140,
              crop.bottom + 200,
            ),
          ),
          isTrue,
        );
        final reopened = pdf_doc.PdfDocument.open(adapter.bytes);
        expect(reopened.page(0).rotation, rotation);
        final signature = reopened.page(0).annotations.single;
        expect(signature.rect.width / signature.rect.height, closeTo(4, .001));
        expect(signature.normalAppearance, isNotNull);
        expect(signature.rect.left, greaterThanOrEqualTo(crop.left));
        expect(signature.rect.bottom, greaterThanOrEqualTo(crop.bottom));
        expect(reopened.page(0).mediaBox.left, closeTo(media.left, .001));
        expect(reopened.page(0).mediaBox.bottom, closeTo(media.bottom, .001));
      }

      final mixed = pw.Document()
        ..addPage(
          pw.Page(
            pageFormat: pdf.PdfPageFormat.a4,
            build: (_) => pw.SizedBox(),
          ),
        )
        ..addPage(
          pw.Page(
            pageFormat: pdf.PdfPageFormat.a4.landscape,
            build: (_) => pw.SizedBox(),
          ),
        );
      final mixedAdapter = PdfEditingMutationAdapter(await mixed.save())
        ..activatePage(1);
      final landscapeCrop = mixedAdapter.pageCropBox();
      expect(landscapeCrop.width, greaterThan(landscapeCrop.height));
      expect(
        mixedAdapter.addSignatureImage(
          _signaturePng(200, 50),
          rect: pdf_doc.PdfRect(
            landscapeCrop.left + 50,
            landscapeCrop.bottom + 50,
            landscapeCrop.left + 250,
            landscapeCrop.bottom + 250,
          ),
        ),
        isTrue,
      );
      final mixedReopened = pdf_doc.PdfDocument.open(mixedAdapter.bytes);
      expect(mixedReopened.page(0).annotations, isEmpty);
      expect(mixedReopened.page(1).annotations.single.rect.width, 200);
      expect(mixedReopened.page(1).annotations.single.rect.height, 50);
    },
  );

  test(
    'save and print preparation preserve signature and original page content',
    () async {
      final document = pw.Document()
        ..addPage(
          pw.Page(
            build: (_) => pw.Center(child: pw.Text('Original page text')),
          ),
        );
      final sourceBytes = await document.save();
      final sourceSnapshot = Uint8List.fromList(sourceBytes);
      final adapter = PdfEditingMutationAdapter(sourceBytes);
      adapter.addFreeText(
        'Existing annotation',
        rect: const pdf_doc.PdfRect(70, 300, 200, 330),
      );
      expect(
        adapter.addSignatureImage(
          _signaturePng(200, 50, transparent: true),
          rect: const pdf_doc.PdfRect(100, 400, 200, 500),
        ),
        isTrue,
      );
      final signed = adapter.bytes;
      final directory = await Directory.systemTemp.createTemp(
        'pdf-print-signature',
      );
      addTearDown(() => directory.delete(recursive: true));
      final target = File(
        '${directory.path}${Platform.pathSeparator}saved.pdf',
      );
      await const PdfBinarySaveService().save(signed, target);
      final reopenedBytes = await target.readAsBytes();
      final reopened = pdf_doc.PdfDocument.open(reopenedBytes);
      expect(reopened.page(0).annotations, hasLength(2));
      final annotation = reopened
          .page(0)
          .annotations
          .singleWhere((value) => value.isImageStamp);
      expect(annotation.rect.width / annotation.rect.height, closeTo(4, .001));
      expect(String.fromCharCodes(reopenedBytes), contains('/SMask'));
      final extracted = sf_pdf.PdfDocument(inputBytes: reopenedBytes);
      try {
        expect(
          sf_pdf.PdfTextExtractor(
            extracted,
          ).extractText().replaceAll(RegExp(r'\s+'), ' '),
          contains('Original page text'),
        );
      } finally {
        extracted.dispose();
      }
      expect(sourceBytes, sourceSnapshot);
      expect(signed, isNot(sourceBytes));
    },
  );

  test(
    'default image placement preserves the embedded image aspect ratio',
    () async {
      final bytes = await const DefaultPdfExportService().createBlankDocument(
        title: 'Signature aspect fixture',
      );
      final adapter = PdfEditingMutationAdapter(bytes);
      final imageBytes = Uint8List.fromList(
        image.encodePng(image.Image(width: 4, height: 2)),
      );
      adapter.addImage(imageBytes);

      final annotation = pdf_doc.PdfDocument.open(
        adapter.bytes,
      ).page(0).annotations.single;
      expect(annotation.rect.width / annotation.rect.height, closeTo(2, .05));
    },
  );

  test('true redaction removes source text from the compacted PDF', () async {
    final document = pw.Document(compress: false);
    document.addPage(
      pw.Page(
        pageFormat: pdf.PdfPageFormat.a4,
        build: (context) => pw.Center(
          child: pw.Text('SECRET-REDACT-ME', style: pw.TextStyle(fontSize: 24)),
        ),
      ),
    );
    final source = PdfSource('redaction.pdf', await document.save());
    addTearDown(source.dispose);
    source.adapter.addRedaction(
      rect: const pdf_doc.PdfRect(100, 350, 500, 500),
    );
    expect(source.adapter.applyRedactions(), isTrue);

    final output = source.bytes;
    expect(String.fromCharCodes(output), isNot(contains('SECRET-REDACT-ME')));
    final reopened = pdf_doc.PdfDocument.open(output);
    expect(reopened.page(0).annotations, isEmpty);
  });

  test(
    'flattening preserves appearance while removing editable annotations',
    () async {
      final source = PdfSource(
        'flatten.pdf',
        await const DefaultPdfExportService().createBlankDocument(
          title: 'Flatten fixture',
        ),
      );
      addTearDown(source.dispose);
      source.adapter.addStamp(
        'FLATTENED',
        rect: const pdf_doc.PdfRect(72, 500, 220, 550),
      );
      expect(source.adapter.flattenAnnotations(), isTrue);

      final reopened = pdf_doc.PdfDocument.open(source.bytes);
      expect(reopened.page(0).annotations, isEmpty);
      expect(source.bytes, containsAll(<int>[37, 80, 68, 70]));
    },
  );

  test(
    'save validation leaves the original PDF untouched on failure',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'pdf-save-failure',
      );
      addTearDown(() => directory.delete(recursive: true));
      final target = File(
        '${directory.path}${Platform.pathSeparator}original.pdf',
      );
      final original = await const DefaultPdfExportService()
          .createBlankDocument(title: 'Original');
      await target.writeAsBytes(original);

      expect(
        () => const PdfBinarySaveService().save(
          Uint8List.fromList('not a pdf'.codeUnits),
          target,
        ),
        throwsA(isA<Exception>()),
      );
      expect(await target.readAsBytes(), original);
    },
  );

  test('saved signatures are available to a new repository instance', () async {
    final directory = await Directory.systemTemp.createTemp('signature-store');
    addTearDown(() => directory.delete(recursive: true));
    Future<Directory> provider() async => directory;
    final first = LocalSignatureRepository(directoryProvider: provider);
    final saved = await first.save(
      Uint8List.fromList(base64Decode(_onePixelPng)),
      name: 'My handwritten signature',
    );

    final reopened = LocalSignatureRepository(directoryProvider: provider);
    final values = await reopened.load();
    expect(values, hasLength(1));
    expect(values.single.id, saved.id);
    expect(values.single.name, 'My handwritten signature');
    expect(values.single.bytes, saved.bytes);
  });

  test(
    'successful save clears unsaved state while preserving undo history',
    () async {
      final source = PdfSource(
        'save-state.pdf',
        await const DefaultPdfExportService().createBlankDocument(
          title: 'Save',
        ),
      );
      addTearDown(source.dispose);
      source.adapter.addFreeText('change');
      final directory = await Directory.systemTemp.createTemp('pdf-save-state');
      addTearDown(() => directory.delete(recursive: true));
      final target = File(
        '${directory.path}${Platform.pathSeparator}saved.pdf',
      );
      await const PdfEngine().save(source, Uri.file(target.path));
      expect(source.isModified, isFalse);
      source.adapter.undo();
      expect(source.isModified, isTrue);
    },
  );
}

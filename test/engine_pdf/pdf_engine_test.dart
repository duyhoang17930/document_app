import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/src/services/signature_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_document/pdf_document.dart' as pdf_doc;

const _onePixelPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
    '+A8AAQUBAScY42YAAAAASUVORK5CYII=';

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
    'handwritten image signatures persist and can move and resize',
    () async {
      final bytes = await const DefaultPdfExportService().createBlankDocument(
        title: 'Signature fixture',
      );
      final adapter = PdfEditingMutationAdapter(bytes);
      final image = Uint8List.fromList(base64Decode(_onePixelPng));
      adapter.addImage(image, rect: const pdf_doc.PdfRect(72, 500, 172, 550));
      final before = adapter.selectedAnnotationRect;
      expect(before, isNotNull);
      expect(adapter.moveSelected(dx: 20, dy: 10), isTrue);
      expect(adapter.resizeSelected(width: 180, height: 70), isTrue);

      final reopened = pdf_doc.PdfDocument.open(adapter.bytes);
      final signature = reopened.page(0).annotations.single;
      expect(signature.subtype, 'Stamp');
      expect(signature.name, isNotNull);
      expect(signature.rect.width, 180);
      expect(signature.rect.height, 70);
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

import 'dart:io';
import 'dart:typed_data';

import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:flutter_test/flutter_test.dart';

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
}

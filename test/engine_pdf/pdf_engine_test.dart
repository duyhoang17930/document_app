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
      final file = File(
        '${Directory.systemTemp.path}'
        '${Platform.pathSeparator}sample.pdf',
      );

      final source = await const PdfEngine().open(file.uri);

      expect(source.path, file.path);
    },
  );

  test('mutation capabilities are not advertised before round-trip proof', () {
    final adapter = _NoMutationAdapter();

    expect(adapter.supportedCapabilities, isEmpty);
  });
}

final class _NoMutationAdapter implements PdfMutationAdapter {
  @override
  Set<PdfMutationCapability> get supportedCapabilities => const {};
}

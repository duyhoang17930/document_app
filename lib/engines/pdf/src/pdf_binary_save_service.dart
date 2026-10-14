import 'dart:io';
import 'dart:typed_data';

import 'package:pdf_document/pdf_document.dart';

import 'package:document_app/core/document_app_core.dart';

/// Validates and atomically persists edited PDF bytes.
///
/// Validation happens against a sibling temporary file before the target is
/// touched. [AtomicFileWriter] then performs the recoverable replacement and
/// preserves the previous target when the replacement fails.
final class PdfBinarySaveService {
  const PdfBinarySaveService({
    AtomicFileWriter writer = const AtomicFileWriter(),
  }) : _writer = writer;

  final AtomicFileWriter _writer;

  Future<void> save(
    Uint8List bytes,
    File target, {
    String password = '',
  }) async {
    final temporary = File(
      '${target.path}.pdf-validation-${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await target.parent.create(recursive: true);
      await temporary.writeAsBytes(bytes, flush: true);
      final candidate = await temporary.readAsBytes();
      _validate(candidate, password: password);
      await _writer.write(target, candidate);
    } finally {
      if (await temporary.exists()) {
        await temporary.delete();
      }
    }
  }

  void _validate(Uint8List bytes, {required String password}) {
    try {
      final document = PdfDocument.open(bytes, password: password);
      if (document.pageCount < 1) {
        throw const CorruptFileFailure();
      }
    } on CorruptFileFailure {
      rethrow;
    } on Object {
      throw const CorruptFileFailure();
    }
  }
}

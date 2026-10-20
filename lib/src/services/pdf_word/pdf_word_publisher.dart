import 'package:flutter/foundation.dart';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import '../local_document_library.dart';
import 'pdf_word_model.dart';

Future<void> _validate(List<int> bytes) =>
    compute(validateDocxBytes, Uint8List.fromList(bytes));

class PdfWordPublisher {
  const PdfWordPublisher({this.files, this.repository, this.persistMetadata});
  final FileService? files;
  final FileRepository? repository;
  final Future<void> Function()? persistMetadata;

  Future<FileItem> save(
    Uint8List bytes,
    String name,
    PdfWordCancellation cancel,
  ) async {
    cancel.check();
    await _validate(bytes);
    cancel.check();
    final library =
        files == null || repository == null || persistMetadata == null
        ? LocalDocumentLibrary.instance
        : null;
    final storage = files ?? await library!.initialize();
    if (storage == null) throw const PdfWordFailure('storage-unavailable');
    final records = repository ?? library!.repository;
    FileItem? item;
    var registered = false;
    try {
      item = await storage.importBytes(
        bytes: bytes,
        name: name,
        validate: (staged) async {
          cancel.check();
          await _validate(staged);
          cancel.check();
        },
      );
      cancel.check();
      registered = true;
      await records.save(item);
      cancel.check();
      await (persistMetadata ?? library!.persistMetadata)();
      cancel.check();
      return item;
    } catch (_) {
      if (item != null) {
        if (registered) {
          try {
            await records.delete(item.id);
            await (persistMetadata ?? library!.persistMetadata)();
          } catch (_) {
            /* Preserve the original failure. */
          }
        }
        try {
          await storage.delete(item);
        } catch (_) {
          /* Best-effort rollback. */
        }
      }
      rethrow;
    }
  }
}

class PdfWordPublished {
  const PdfWordPublished(this.item, this.warnings);
  final FileItem item;
  final List<String> warnings;
}

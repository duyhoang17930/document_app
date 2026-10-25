import 'package:flutter/foundation.dart';
import 'package:document_app/core/document_app_core.dart';
import '../local_document_library.dart';
import 'word_pdf_cancel.dart';
import 'word_pdf_codec.dart';

Future<void> validateWordPdfStaged(List<int> bytes) async {
  await compute(validateWordPdf, Uint8List.fromList(bytes));
}

/// Publishes only a parsed, complete PDF, with unique naming and atomic staging.
class WordPdfPublisher {
  const WordPdfPublisher({this.files, this.repository, this.persistMetadata});
  final FileService? files;
  final FileRepository? repository;
  final Future<void> Function()? persistMetadata;

  Future<FileItem> save(
    Uint8List bytes,
    String name,
    WordPdfCancellation cancel,
  ) async {
    cancel.check();
    // Validate the actual staged file in AtomicFileWriter below; parsing the
    // in-memory output first would repeat the same full PDF pass.
    final library =
        files == null || repository == null || persistMetadata == null
        ? LocalDocumentLibrary.instance
        : null;
    final storage = files ?? await library!.initialize();
    if (storage == null) throw StateError('pdfStorageUnavailable');
    final records = repository ?? library!.repository;
    FileItem? item;
    var registered = false;
    try {
      item = await storage.importBytes(
        bytes: bytes,
        name: name,
        validate: (staged) async {
          cancel.check();
          await validateWordPdfStaged(staged);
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
          } catch (_) {
            /* Keep the original failure. */
          }
        }
        try {
          await storage.delete(item);
        } catch (_) {
          /* No unfinished PDF was registered. */
        }
      }
      rethrow;
    }
  }
}

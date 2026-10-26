import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';

import 'docx_validation.dart';

/// Shared persistence boundary for the native and bundled-web Word editors.
class DocxFileStore {
  const DocxFileStore({
    this.writer = const AtomicFileWriter(),
    this.exportDirectory,
  });

  final AtomicFileWriter writer;
  final Directory? exportDirectory;

  Future<bool> recover(Uri source) =>
      writer.recover(_file(source), validate: _validateFile);

  Future<Uint8List> read(Uri source, {String? correlationId}) async {
    final id = correlationId ?? '${DateTime.now().microsecondsSinceEpoch}';
    final file = _file(source);
    final recoveryWatch = Stopwatch()..start();
    await recover(source);
    debugPrint(
      '[WordOpenPerf] id=$id phase=file_recovery ms=${recoveryWatch.elapsedMilliseconds}',
    );
    final readWatch = Stopwatch()..start();
    final bytes = await file.readAsBytes();
    debugPrint(
      '[WordOpenPerf] id=$id phase=file_read ms=${readWatch.elapsedMilliseconds} bytes=${bytes.lengthInBytes}',
    );
    final validationWatch = Stopwatch()..start();
    if (bytes.length < 64 * 1024) {
      validateDocxBytes(bytes);
    } else {
      await compute(validateDocxBytes, bytes);
    }
    debugPrint(
      '[WordOpenPerf] id=$id phase=docx_validation ms=${validationWatch.elapsedMilliseconds}',
    );
    return bytes;
  }

  /// Copies parts synchronously, before the first await, so edits made while
  /// compression or disk I/O is running belong to the next save.
  Future<Uint8List> snapshot(OoxmlPackage package) {
    final parts = {
      for (final name in package.partNames) name: package.partBytes(name),
    };
    return compute(_encodeSnapshot, parts);
  }

  Future<void> write(Uri target, Uint8List bytes) =>
      writer.write(_file(target), bytes, validate: _validateFile);

  /// Save as preserves the source's dirty state and always creates a DOCX.
  Future<FileItem> saveAs(
    FileService files, {
    required Uint8List bytes,
    required String name,
  }) async {
    final snapshot = Uint8List.fromList(bytes);
    await compute(validateDocxBytes, snapshot);
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw const FormatException('Empty document name.');
    final docxName = trimmed.toLowerCase().endsWith('.docx')
        ? trimmed
        : '$trimmed.docx';
    return files.importBytes(
      bytes: snapshot,
      name: docxName,
      validate: (staged) =>
          compute(validateDocxBytes, Uint8List.fromList(staged)),
    );
  }

  /// Returns a unique temporary DOCX URI. The caller owns this exported copy;
  /// exporting never replaces the source or marks it as saved.
  Future<Uri> export(Uint8List bytes) async {
    final snapshot = Uint8List.fromList(bytes);
    final root = exportDirectory ?? await getTemporaryDirectory();
    await root.create(recursive: true);
    final directory = await root.createTemp('document-app-word-export-');
    final target = File('${directory.path}/document.docx');
    try {
      await write(target.uri, snapshot);
      return target.uri;
    } catch (_) {
      try {
        await directory.delete(recursive: true);
      } on FileSystemException {
        // Keep the original export error if temporary cleanup also fails.
      }
      rethrow;
    }
  }

  File _file(Uri uri) {
    if (uri.scheme != 'file') {
      throw const UnsupportedFileFailure('non-file DOCX location');
    }
    return File.fromUri(uri);
  }

  static Future<void> _validateFile(File file) =>
      compute(_validateDocxFile, file.path);
}

Uint8List _encodeSnapshot(Map<String, Uint8List> parts) {
  final archive = Archive();
  for (final part in parts.entries) {
    archive.addFile(ArchiveFile.bytes(part.key, part.value));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Future<void> _validateDocxFile(String path) async =>
    validateDocxBytes(await File(path).readAsBytes());

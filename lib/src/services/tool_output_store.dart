import 'dart:io';
import 'dart:typed_data';

import 'package:document_app/core/document_app_core.dart';

import 'local_document_library.dart';

final class ToolOutputPart {
  const ToolOutputPart({
    required this.name,
    required this.type,
    required this.bytes,
    this.previewPassword,
  }) : assert(bytes != null),
       stagedFile = null;

  const ToolOutputPart.staged({
    required this.name,
    required this.type,
    required this.stagedFile,
    this.previewPassword,
  }) : assert(type == DocumentFileType.image),
       bytes = null;

  final String name;
  final DocumentFileType type;
  final Uint8List? bytes;
  final File? stagedFile;

  /// Used only while previewing; never persisted with the output file.
  final String? previewPassword;

  Future<Uint8List> readBytes() async {
    final memory = bytes;
    if (memory != null) return memory;
    final file = stagedFile;
    if (file == null || !await file.exists()) {
      throw const FormatException('The staged output is unavailable.');
    }
    return file.readAsBytes();
  }

  Future<int> lengthInBytes() async {
    final memory = bytes;
    if (memory != null) return memory.lengthInBytes;
    final file = stagedFile;
    if (file == null || !await file.exists()) return 0;
    return file.length();
  }
}

final class ToolOutputDraft {
  ToolOutputDraft({
    required ToolOutputPart primary,
    List<ToolOutputPart> more = const [],
    this.conversion = false,
    Future<void> Function()? cleanup,
  }) : parts = [primary, ...more],
       _cleanup = cleanup;

  final List<ToolOutputPart> parts;
  final bool conversion;
  Future<void> Function()? _cleanup;

  ToolOutputPart get primary => parts.first;

  Future<void> dispose() async {
    final cleanup = _cleanup;
    if (cleanup == null) return;
    _cleanup = null;
    await cleanup();
  }
}

/// Persists generated outputs as unique app-owned files and registers every
/// file in the durable repository. Source files are never used as targets.
final class LocalToolOutputStore {
  const LocalToolOutputStore({
    this.fileService,
    this.repository,
    this.persistMetadata,
  });

  final FileService? fileService;
  final FileRepository? repository;
  final Future<void> Function()? persistMetadata;

  Future<List<FileItem>> save(List<ToolOutputPart> parts) async {
    if (parts.isEmpty) throw const FormatException('No output was produced.');
    final library =
        fileService == null || repository == null || persistMetadata == null
        ? LocalDocumentLibrary.instance
        : null;
    final service = fileService ?? await library!.initialize();
    if (service == null) throw StateError('Local storage is unavailable.');
    final targetRepository = repository ?? library!.repository;
    final saved = <FileItem>[];
    for (final part in parts) {
      final item = await service.importBytes(
        bytes: await part.readBytes(),
        name: part.name,
      );
      await targetRepository.save(item);
      saved.add(item);
    }
    await (persistMetadata ?? library!.persistMetadata)();
    return saved;
  }
}

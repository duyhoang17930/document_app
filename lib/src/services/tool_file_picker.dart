import 'dart:io';

import 'package:file_picker/file_picker.dart';

import 'package:document_app/core/document_app_core.dart';

import 'local_document_library.dart';

/// File types that a Tool Hub action can consume.
final class ToolFilePickerSpec {
  const ToolFilePickerSpec({
    required this.types,
    this.allowUnknown = false,
    this.allowMultiple = false,
  });

  final Set<DocumentFileType> types;
  final bool allowUnknown;
  final bool allowMultiple;

  List<String> get extensions => [
    for (final type in types)
      if (type == DocumentFileType.image) ...const [
        'jpg',
        'jpeg',
        'png',
        'webp',
      ] else if (type != DocumentFileType.unknown)
        type.extension,
  ];
}

/// Reusable bridge between the Tool Hub and the app-owned document library.
///
/// Device-picked files are copied into the app sandbox before an operation is
/// allowed to consume them. This gives every operation the same repository and
/// permission semantics as files imported from the Files page.
final class ToolFilePicker {
  const ToolFilePicker();

  Future<List<FileItem>> pickFromDevice(ToolFilePickerSpec spec) async {
    final library = LocalDocumentLibrary.instance;
    final service = await library.initialize();
    if (service == null) throw StateError('Local storage is unavailable.');

    final result = await FilePicker.pickFiles(
      allowMultiple: spec.allowMultiple,
      withData: true,
      type: spec.allowUnknown ? FileType.any : FileType.custom,
      allowedExtensions: spec.allowUnknown ? null : spec.extensions,
    );
    if (result == null || result.files.isEmpty) return const [];

    final imported = <FileItem>[];
    for (final picked in result.files) {
      final bytes =
          picked.bytes ??
          (picked.path == null ? null : await File(picked.path!).readAsBytes());
      if (bytes == null || bytes.isEmpty) {
        throw const CorruptFileFailure();
      }
      final type = DocumentFileType.fromFileName(picked.name);
      if (!spec.allowUnknown && !spec.types.contains(type)) {
        throw UnsupportedFileFailure(picked.name);
      }
      ToolFileValidator.validateBytes(type, bytes);
      final item = await service.importBytes(bytes: bytes, name: picked.name);
      await library.repository.save(item);
      imported.add(item);
    }
    await library.persistMetadata();
    return imported;
  }
}

/// Lightweight content validation used before an engine is invoked.
final class ToolFileValidator {
  const ToolFileValidator._();

  static void validateBytes(DocumentFileType type, List<int> bytes) {
    if (bytes.isEmpty) throw const CorruptFileFailure();
    switch (type) {
      case DocumentFileType.pdf:
        if (!_startsWith(bytes, const [37, 80, 68, 70])) {
          throw const CorruptFileFailure();
        }
      case DocumentFileType.docx:
      case DocumentFileType.xlsx:
      case DocumentFileType.pptx:
        if (!_startsWith(bytes, const [80, 75, 3, 4])) {
          throw const CorruptFileFailure();
        }
      case DocumentFileType.image:
        if (!_isSupportedImage(bytes)) throw const CorruptFileFailure();
      case DocumentFileType.zip:
        if (!_startsWith(bytes, const [80, 75, 3, 4]) &&
            !_startsWith(bytes, const [80, 75, 5, 6])) {
          throw const CorruptFileFailure();
        }
      case DocumentFileType.unknown:
        break;
    }
  }

  static bool _startsWith(List<int> bytes, List<int> prefix) {
    if (bytes.length < prefix.length) return false;
    for (var index = 0; index < prefix.length; index++) {
      if (bytes[index] != prefix[index]) return false;
    }
    return true;
  }

  static bool _isSupportedImage(List<int> bytes) {
    final png = _startsWith(bytes, const [137, 80, 78, 71, 13, 10, 26, 10]);
    final jpeg = _startsWith(bytes, const [255, 216, 255]);
    final webp =
        bytes.length >= 12 &&
        String.fromCharCodes(bytes.take(4)) == 'RIFF' &&
        String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP';
    return png || jpeg || webp;
  }
}

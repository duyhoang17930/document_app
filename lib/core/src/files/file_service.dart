import 'dart:async';
import 'dart:io';
import 'dart:math';

import '../errors/core_failure.dart';
import '../models/document_file_type.dart';
import '../models/file_item.dart';
import 'atomic_file_writer.dart';
import 'document_location.dart';
import 'file_name_sanitizer.dart';

typedef FileBytesValidator = FutureOr<void> Function(List<int> bytes);

abstract interface class FileService {
  /// Validates the staged bytes, when supplied, before publishing the import.
  Future<FileItem> importBytes({
    required List<int> bytes,
    required String name,
    FileBytesValidator? validate,
  });

  Future<List<int>> read(FileItem item);

  Future<void> write(FileItem item, List<int> bytes);

  Future<void> delete(FileItem item);
}

/// App-sandbox implementation. Platform file pickers and persisted grants are
/// intentionally outside this class and should adapt into [DocumentLocation].
final class SandboxFileService implements FileService {
  SandboxFileService({required Directory root, AtomicFileWriter? writer})
    : _root = root,
      _writer = writer ?? const AtomicFileWriter();

  final Directory _root;
  final AtomicFileWriter _writer;
  static final _imports = <String, Future<void>>{};

  /// Rename inside the sandbox without replacing an existing document.
  Future<FileItem> rename(FileItem item, String name) async {
    final source = _fileFor(item);
    final safe = sanitizeFileName(name);
    if (safe != name.trim() ||
        safe.isEmpty ||
        DocumentFileType.fromFileName(safe) != item.type) {
      throw const FormatException('Invalid file name or extension.');
    }
    if (safe == item.name) return item;
    final target = File('${_root.path}${Platform.pathSeparator}$safe');
    if (await target.exists()) {
      throw const FormatException('File already exists.');
    }
    await source.rename(target.path);
    return item.copyWith(name: safe, location: SandboxLocation(target.path));
  }

  @override
  Future<FileItem> importBytes({
    required List<int> bytes,
    required String name,
    FileBytesValidator? validate,
  }) async {
    final key = _root.absolute.uri.normalizePath().toFilePath();
    final previous = _imports[key] ?? Future<void>.value();
    final done = Completer<void>();
    _imports[key] = done.future;
    final snapshot = List<int>.of(bytes);
    await previous;
    try {
      return await _importBytes(
        bytes: snapshot,
        name: name,
        validate: validate,
      );
    } finally {
      done.complete();
      if (identical(_imports[key], done.future)) _imports.remove(key);
    }
  }

  Future<FileItem> _importBytes({
    required List<int> bytes,
    required String name,
    FileBytesValidator? validate,
  }) async {
    await _root.create(recursive: true);
    final safeName = await _uniqueName(sanitizeFileName(name));
    final file = File('${_root.path}${Platform.pathSeparator}$safeName');
    await _writer.write(
      file,
      bytes,
      validate: validate == null
          ? null
          : (file) async => validate(await file.readAsBytes()),
    );
    final now = DateTime.now();
    return FileItem(
      id: 'file-${DateTime.now().microsecondsSinceEpoch}-${List.generate(16, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join()}',
      name: safeName,
      type: DocumentFileType.fromFileName(safeName),
      location: SandboxLocation(file.path),
      sizeBytes: bytes.length,
      modifiedAt: now,
    );
  }

  @override
  Future<List<int>> read(FileItem item) async {
    final file = _fileFor(item);
    if (!await file.exists()) throw NotFoundFailure(item.name);
    return file.readAsBytes();
  }

  @override
  Future<void> write(FileItem item, List<int> bytes) async {
    await _writer.write(_fileFor(item), bytes);
  }

  @override
  Future<void> delete(FileItem item) async {
    final file = _fileFor(item);
    if (!await file.exists()) return;
    await file.delete();
  }

  File _fileFor(FileItem item) {
    final location = item.location;
    if (location is! SandboxLocation) {
      throw const PermissionFailure();
    }
    final rootPath = _root.absolute.path;
    final filePath = File(location.path).absolute.path;
    final rootPrefix = rootPath.endsWith(Platform.pathSeparator)
        ? rootPath
        : '$rootPath${Platform.pathSeparator}';
    if (filePath != rootPath && !filePath.startsWith(rootPrefix)) {
      throw const PermissionFailure();
    }
    return File(filePath);
  }

  Future<String> _uniqueName(String name) async {
    var candidate = name;
    var suffix = 1;
    while (await _nameInUse(candidate)) {
      final dot = name.lastIndexOf('.');
      final stem = dot > 0 ? name.substring(0, dot) : name;
      final extension = dot > 0 ? name.substring(dot) : '';
      candidate = '$stem ($suffix)$extension';
      suffix++;
    }
    return candidate;
  }

  Future<bool> _nameInUse(String name) async {
    final path = '${_root.path}${Platform.pathSeparator}$name';
    for (final candidate in [path, '$path.bak', '$path.tmp']) {
      if (await FileSystemEntity.type(candidate, followLinks: false) !=
          FileSystemEntityType.notFound) {
        return true;
      }
    }
    return false;
  }
}

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as path;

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

/// App-sandbox implementation. Persisted sandbox locations are absolute paths
/// rooted in [root]. Symlink aliases in a document path are rejected.
final class SandboxFileService implements FileService {
  SandboxFileService({required Directory root, AtomicFileWriter? writer})
    : _root = root,
      _writer = writer ?? const AtomicFileWriter();

  final Directory _root;
  final AtomicFileWriter _writer;
  static final _paths = path.Context(
    style: Platform.isWindows ? path.Style.windows : path.Style.posix,
  );

  /// Renames without replacing an existing document. When [commit] is
  /// supplied, the binary and repository metadata update share the sandbox lock.
  Future<FileItem> rename(
    FileItem item,
    String name, {
    Future<void> Function(FileItem)? commit,
  }) => _writer.withDirectoryLock(_root, () async {
    final renamed = await _renameLocked(item, name);
    if (commit == null) return renamed;
    try {
      await commit(renamed);
      return renamed;
    } catch (error, stackTrace) {
      try {
        await _renameLocked(renamed, item.name);
      } on Object catch (rollbackError) {
        throw FileSystemException(
          'Rename metadata failed and binary rollback also failed: $rollbackError',
          (renamed.location as SandboxLocation).path,
        );
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
  });

  Future<FileItem> _renameLocked(FileItem item, String name) async {
    final safe = sanitizeFileName(name);
    if (safe != name.trim() ||
        safe.isEmpty ||
        DocumentFileType.fromFileName(safe) != item.type) {
      throw const FormatException('Invalid file name or extension.');
    }
    if (safe == item.name) return item;

    final source = await _fileFor(item);
    await _writer.recover(source);
    if (await FileSystemEntity.type(source.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw NotFoundFailure(item.name);
    }

    final rootPath = await _canonicalRootPath();
    final target = File(_paths.join(rootPath, safe));
    final targetItem = item.copyWith(
      name: safe,
      location: SandboxLocation(target.path),
    );
    final validatedTarget = await _fileFor(targetItem);
    return _writer.withExclusiveFiles([source, validatedTarget], () async {
      if (await FileSystemEntity.type(source.path, followLinks: false) !=
          FileSystemEntityType.file) {
        throw NotFoundFailure(item.name);
      }
      if (await FileSystemEntity.type(
            validatedTarget.path,
            followLinks: false,
          ) !=
          FileSystemEntityType.notFound) {
        throw const FormatException('File already exists.');
      }
      await source.rename(validatedTarget.path);
      return item.copyWith(
        name: safe,
        location: SandboxLocation(validatedTarget.path),
        modifiedAt: DateTime.now(),
      );
    });
  }

  @override
  Future<FileItem> importBytes({
    required List<int> bytes,
    required String name,
    FileBytesValidator? validate,
  }) async {
    final snapshot = List<int>.of(bytes);
    return _writer.withDirectoryLock(_root, () async {
      await _root.create(recursive: true);
      return _importBytes(bytes: snapshot, name: name, validate: validate);
    });
  }

  Future<FileItem> _importBytes({
    required List<int> bytes,
    required String name,
    FileBytesValidator? validate,
  }) async {
    final rootPath = await _canonicalRootPath();
    final safeName = await _uniqueName(rootPath, sanitizeFileName(name));
    final file = File(_paths.join(rootPath, safeName));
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
  Future<List<int>> read(FileItem item) =>
      _writer.withDirectoryLock(_root, () async {
        final file = await _fileFor(item);
        if (await FileSystemEntity.type(file.path, followLinks: false) !=
            FileSystemEntityType.file) {
          throw NotFoundFailure(item.name);
        }
        return file.readAsBytes();
      });

  @override
  Future<void> write(FileItem item, List<int> bytes) =>
      _writer.withDirectoryLock(_root, () async {
        final file = await _fileFor(item);
        if (await FileSystemEntity.type(file.path, followLinks: false) !=
            FileSystemEntityType.file) {
          throw NotFoundFailure(item.name);
        }
        await _writer.write(file, bytes, requireExisting: true);
      });

  /// Keeps a validated app-owned source in place while a coordinated editor
  /// operation reads or writes it.
  Future<T> withExistingFile<T>(
    FileItem item,
    Future<T> Function(File file) action,
  ) => withValidatedFilePath(item, action, requireExisting: true);

  /// Runs a storage operation with a validated sandbox path and directory
  /// lock. [requireExisting] may be false for recovery, where a valid sibling
  /// staging file can exist even if the primary file is missing.
  Future<T> withValidatedFilePath<T>(
    FileItem item,
    Future<T> Function(File file) action, {
    bool requireExisting = false,
  }) => _writer.withDirectoryLock(_root, () async {
    final file = await _fileFor(item);
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type == FileSystemEntityType.link) throw const PermissionFailure();
    if (type != FileSystemEntityType.file &&
        type != FileSystemEntityType.notFound) {
      throw const PermissionFailure();
    }
    if (requireExisting && type != FileSystemEntityType.file) {
      throw NotFoundFailure(item.name);
    }
    return action(file);
  });

  /// Writes an app-owned sidecar next to a validated document while excluding
  /// rename/delete operations on that document.
  Future<void> writeSiblingArtifact(
    FileItem item, {
    required String suffix,
    required List<int> bytes,
  }) async {
    _validateArtifactSuffix(suffix);
    await withExistingFile(item, (source) {
      return _writer.write(File('${source.path}$suffix'), bytes);
    });
  }

  /// Removes known app-owned sidecars without following links. Missing primary
  /// files are allowed so discard can clean recovery after a concurrent rename.
  Future<void> deleteSiblingArtifacts(
    FileItem item, {
    required Iterable<String> suffixes,
  }) async {
    final checkedSuffixes = suffixes.toSet().toList(growable: false);
    for (final suffix in checkedSuffixes) {
      _validateArtifactSuffix(suffix);
    }
    await withValidatedFilePath(item, (source) async {
      for (final suffix in checkedSuffixes) {
        final artifact = File('${source.path}$suffix');
        final type = await FileSystemEntity.type(
          artifact.path,
          followLinks: false,
        );
        if (type == FileSystemEntityType.notFound) continue;
        if (type != FileSystemEntityType.file) {
          throw const PermissionFailure();
        }
        await _writer.withExclusiveFiles([artifact], artifact.delete);
      }
    });
  }

  void _validateArtifactSuffix(String suffix) {
    if (!suffix.startsWith('.') ||
        suffix.length < 2 ||
        suffix.contains('/') ||
        suffix.contains(r'\') ||
        suffix.contains('..')) {
      throw const FormatException('Invalid sandbox artifact suffix.');
    }
  }

  @override
  Future<void> delete(FileItem item) =>
      _writer.withDirectoryLock(_root, () async {
        final file = await _fileFor(item);
        await _writer.recover(file);
        final type = await FileSystemEntity.type(file.path, followLinks: false);
        if (type == FileSystemEntityType.notFound) return;
        if (type != FileSystemEntityType.file) {
          throw const PermissionFailure();
        }
        await _writer.withExclusiveFiles([file], file.delete);
      });

  Future<String> _canonicalRootPath() async {
    await _root.create(recursive: true);
    return _root.resolveSymbolicLinks();
  }

  Future<File> _fileFor(FileItem item) async {
    final location = item.location;
    if (location is! SandboxLocation) throw const PermissionFailure();

    final rawPath = location.path;
    if (!_paths.isAbsolute(rawPath) ||
        _paths.split(rawPath).contains('..') ||
        (!Platform.isWindows && rawPath.contains(r'\'))) {
      throw const PermissionFailure();
    }

    final lexicalTarget = _paths.normalize(_paths.absolute(rawPath));
    final lexicalRoots = {
      _paths.normalize(_paths.absolute(_root.path)),
      _paths.normalize(_paths.absolute(await _canonicalRootPath())),
    };
    final relative = lexicalRoots
        .map((root) => _paths.relative(lexicalTarget, from: root))
        .where(_isStrictChild)
        .firstOrNull;
    if (relative == null) throw const PermissionFailure();

    final rootPath = await _canonicalRootPath();
    final segments = _paths.split(relative);
    var resolved = rootPath;
    for (final segment in segments) {
      if (segment.isEmpty || segment == '.' || segment == '..') {
        throw const PermissionFailure();
      }
      resolved = _paths.join(resolved, segment);
      final type = await FileSystemEntity.type(resolved, followLinks: false);
      if (type == FileSystemEntityType.link) {
        throw const PermissionFailure();
      }
      if (type == FileSystemEntityType.notFound) continue;
      resolved = await File(resolved).resolveSymbolicLinks();
      if (!_isWithinRoot(rootPath, resolved)) {
        throw const PermissionFailure();
      }
    }
    if (_paths.basename(resolved).toLowerCase() ==
        documentAppStorageLockName.toLowerCase()) {
      throw const PermissionFailure();
    }
    return File(resolved);
  }

  bool _isStrictChild(String relative) {
    if (relative.isEmpty || relative == '.' || _paths.isAbsolute(relative)) {
      return false;
    }
    final segments = _paths.split(relative);
    return segments.isNotEmpty &&
        segments.first != '..' &&
        !segments.contains('..');
  }

  bool _isWithinRoot(String root, String target) {
    final relative = _paths.relative(target, from: root);
    if (relative == '.') return true;
    if (_paths.isAbsolute(relative)) return false;
    final segments = _paths.split(relative);
    return segments.isNotEmpty &&
        segments.first != '..' &&
        !segments.contains('..');
  }

  Future<String> _uniqueName(String rootPath, String name) async {
    var candidate = name;
    var suffix = 1;
    while (await _nameInUse(rootPath, candidate)) {
      final dot = name.lastIndexOf('.');
      final stem = dot > 0 ? name.substring(0, dot) : name;
      final extension = dot > 0 ? name.substring(dot) : '';
      candidate = '$stem ($suffix)$extension';
      suffix++;
    }
    return candidate;
  }

  Future<bool> _nameInUse(String rootPath, String name) async {
    final candidatePath = _paths.join(rootPath, name);
    for (final candidate in [
      candidatePath,
      '$candidatePath.bak',
      '$candidatePath.tmp',
    ]) {
      if (await FileSystemEntity.type(candidate, followLinks: false) !=
          FileSystemEntityType.notFound) {
        return true;
      }
    }
    return false;
  }
}

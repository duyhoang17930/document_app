import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as path;

import '../errors/core_failure.dart';
import '../models/document_file_type.dart';
import '../models/file_item.dart';
import 'atomic_file_writer.dart';
import 'app_storage_namespace.dart';
import 'document_location.dart';
import 'file_name_sanitizer.dart';

typedef FileBytesValidator = FutureOr<void> Function(List<int> bytes);

const _ownedArtifactDirectoryPrefix = 'artifact-';
const _ownedArtifactManifestName = 'owner.json';
const _ownedArtifactPayloadName = 'payload';
const _ownedArtifactFormat = 'documentapp.sandbox-artifact.v1';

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
    if (identical(renamed, item)) return item;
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
    final source = await _fileFor(item);
    if (safe == item.name) {
      await _validateSameNameSource(source, item);
      return item;
    }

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
    await withExistingFile(item, (source) async {
      final directories = await _ownedArtifactDirectories(
        item,
        suffix,
        create: true,
      );
      if (directories.length != 1) {
        throw FileSystemException(
          'Ambiguous owned recovery artifact',
          source.path,
        );
      }
      await _writer.write(
        File(_paths.join(directories.single.path, _ownedArtifactPayloadName)),
        bytes,
        coordinationDirectory: _root,
      );
    });
  }

  /// Returns the app-owned recovery file for [item], if one exists.
  /// Legacy sibling files are deliberately not adopted by suffix alone.
  Future<File?> siblingArtifactFile(
    FileItem item, {
    required String suffix,
  }) async {
    _validateArtifactSuffix(suffix);
    return withValidatedFilePath(item, (source) async {
      final directories = await _ownedArtifactDirectories(
        item,
        suffix,
        create: false,
      );
      if (directories.isEmpty) return null;
      if (directories.length != 1) {
        throw FileSystemException(
          'Ambiguous owned recovery artifact',
          source.path,
        );
      }
      final payload = File(
        _paths.join(directories.single.path, _ownedArtifactPayloadName),
      );
      await _writer.recover(payload, coordinationDirectory: _root);
      final type = await FileSystemEntity.type(
        payload.path,
        followLinks: false,
      );
      if (type == FileSystemEntityType.notFound) return null;
      if (type != FileSystemEntityType.file) {
        throw const PermissionFailure();
      }
      return payload;
    }, requireExisting: true);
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
        final directories = await _ownedArtifactDirectories(
          item,
          suffix,
          create: false,
        );
        for (final directory in directories) {
          final payload = File(
            _paths.join(directory.path, _ownedArtifactPayloadName),
          );
          await _writer.recover(payload, coordinationDirectory: _root);
          final type = await FileSystemEntity.type(
            payload.path,
            followLinks: false,
          );
          if (type == FileSystemEntityType.link ||
              (type != FileSystemEntityType.notFound &&
                  type != FileSystemEntityType.file)) {
            throw const PermissionFailure();
          }
          if (type == FileSystemEntityType.file) await payload.delete();

          final manifest = File(
            _paths.join(directory.path, _ownedArtifactManifestName),
          );
          final manifestType = await FileSystemEntity.type(
            manifest.path,
            followLinks: false,
          );
          if (manifestType == FileSystemEntityType.file) {
            await manifest.delete();
          } else if (manifestType != FileSystemEntityType.notFound) {
            throw const PermissionFailure();
          }
          if (await directory.list(followLinks: false).isEmpty) {
            await directory.delete();
          }
        }
      }
    });
  }

  Future<List<Directory>> _ownedArtifactDirectories(
    FileItem item,
    String suffix, {
    required bool create,
  }) async {
    final canonicalRoot = await _canonicalRootPath();
    final roots = create
        ? [await _writer.privateStorageDirectory(_root)]
        : await AppStorageNamespace.findOwned(_root);
    if (roots.isEmpty) return const [];

    final artifacts = Directory(_paths.join(roots.first.path, 'artifacts'));
    final artifactsType = await FileSystemEntity.type(
      artifacts.path,
      followLinks: false,
    );
    if (artifactsType == FileSystemEntityType.notFound) {
      if (!create) return const [];
      await artifacts.create(recursive: false);
    } else if (artifactsType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Unsafe private artifact directory',
        artifacts.path,
      );
    }

    final directories = <Directory>[];
    await for (final entity in artifacts.list(followLinks: false)) {
      if (_paths
              .basename(entity.path)
              .startsWith(_ownedArtifactDirectoryPrefix) &&
          await FileSystemEntity.type(entity.path, followLinks: false) ==
              FileSystemEntityType.directory) {
        final directory = Directory(entity.path);
        final manifest = File(
          _paths.join(directory.path, _ownedArtifactManifestName),
        );
        if (await FileSystemEntity.type(manifest.path, followLinks: false) !=
            FileSystemEntityType.file) {
          continue;
        }
        try {
          final value = jsonDecode(await manifest.readAsString());
          if (value is Map &&
              value['format'] == _ownedArtifactFormat &&
              value['version'] == 1 &&
              value['root'] is String &&
              _samePath(value['root'] as String, canonicalRoot) &&
              value['fileId'] == item.id &&
              value['suffix'] == suffix) {
            directories.add(directory);
          }
        } on FormatException {
          // An incomplete or unknown artifact manifest is never adopted.
        }
      }
    }
    if (directories.isNotEmpty || !create) return directories;

    final random = Random.secure();
    for (var attempt = 0; attempt < 8; attempt++) {
      final id = List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      final directory = Directory(
        _paths.join(artifacts.path, '$_ownedArtifactDirectoryPrefix$id'),
      );
      try {
        await directory.create(recursive: false);
      } on FileSystemException {
        continue;
      }
      final manifest = File(
        _paths.join(directory.path, _ownedArtifactManifestName),
      );
      try {
        await manifest.create(exclusive: true);
        await manifest.writeAsString(
          jsonEncode({
            'format': _ownedArtifactFormat,
            'version': 1,
            'root': canonicalRoot,
            'fileId': item.id,
            'suffix': suffix,
          }),
          flush: true,
        );
        return [directory];
      } on FileSystemException {
        // Leave an incomplete directory untouched; the next operation uses a
        // fresh random directory rather than inferring ownership from its name.
      }
    }
    throw FileSystemException(
      'Unable to reserve an owned recovery artifact directory',
      artifacts.path,
    );
  }

  bool _samePath(String left, String right) {
    final normalizedLeft = _paths.normalize(_paths.absolute(left));
    final normalizedRight = _paths.normalize(_paths.absolute(right));
    return Platform.isWindows
        ? normalizedLeft.toLowerCase() == normalizedRight.toLowerCase()
        : normalizedLeft == normalizedRight;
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

  Future<void> _validateSameNameSource(File source, FileItem item) async {
    final type = await FileSystemEntity.type(source.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      throw NotFoundFailure(item.name);
    }
    if (type != FileSystemEntityType.file) {
      throw const PermissionFailure();
    }

    final sourceName = _paths.basename(source.path);
    final sameName = Platform.isWindows
        ? sourceName.toLowerCase() == item.name.toLowerCase()
        : sourceName == item.name;
    if (!sameName) throw const PermissionFailure();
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
    return await FileSystemEntity.type(candidatePath, followLinks: false) !=
        FileSystemEntityType.notFound;
  }
}

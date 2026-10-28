import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:path/path.dart' as path;

import 'app_storage_namespace.dart';

/// Stable advisory lock shared by cooperating DocumentApp processes.
const documentAppStorageLockName = '.documentapp-operation.lock';

const _operationsDirectoryName = 'operations';
const _transactionManifestName = 'transaction.json';
const _transactionFormat = 'documentapp.atomic-write.v1';
const _payloadName = 'payload';
const _backupName = 'backup';
const _restoreName = 'restore';

/// Stages and validates bytes before replacing a file. Directory locks
/// coordinate save, recovery, import and rename across service instances.
final class AtomicFileWriter {
  const AtomicFileWriter();

  static final _pending = <String, Future<void>>{};
  static final _directoryPending = <String, Future<void>>{};
  static final Object _heldDirectoryLocksKey = Object();

  Future<void> write(
    File target,
    List<int> bytes, {
    FutureOr<void> Function(File)? validate,
    bool requireExisting = false,
    Directory? coordinationDirectory,
  }) async {
    final snapshot = Uint8List.fromList(bytes);
    if (_paths.basename(target.path).toLowerCase() ==
        documentAppStorageLockName.toLowerCase()) {
      throw FileSystemException(
        'Reserved storage coordination file',
        target.path,
      );
    }
    await target.parent.create(recursive: true);
    await withDirectoryLock(coordinationDirectory ?? target.parent, () {
      return _exclusive(target, () async {
        await _recover(target, validate);
        final targetType = await FileSystemEntity.type(
          target.path,
          followLinks: false,
        );
        if (targetType == FileSystemEntityType.link) {
          throw FileSystemException(
            'Refusing a symbolic link in an atomic save',
            target.path,
          );
        }
        if (requireExisting && targetType == FileSystemEntityType.notFound) {
          throw FileSystemException(
            'The source document no longer exists',
            target.path,
          );
        }

        final transaction = await _newTransaction(target);
        final temporary = transaction.payload;
        final backup = transaction.backup;
        try {
          await temporary.writeAsBytes(snapshot, flush: true);
          await validate?.call(temporary);
          if (targetType != FileSystemEntityType.notFound) {
            await target.copy(backup.path);
            await _flush(backup);
          }
          await temporary.rename(target.path);
        } catch (_) {
          // Recovery only sees operation directories with a valid ownership
          // manifest. A legacy sibling .tmp/.bak is never treated as ours.
          try {
            await _recover(target, validate);
          } catch (_) {
            // Preserve the write error and leave owned recovery data in place.
          }
          rethrow;
        }
        // A cleanup failure after commit must not turn a successful save into
        // a failed save. The owned manifest lets recovery clean it next time.
        await _cleanupTransaction(transaction);
      });
    });
  }

  /// Returns the verified private namespace on the same filesystem as
  /// [parent]. Used by sandbox-owned persistent recovery artifacts.
  Future<Directory> privateStorageDirectory(Directory parent) =>
      AppStorageNamespace.ensure(parent);

  /// Reads a complete file while excluding coordinated rename and save work.
  Future<Uint8List> read(File source) async {
    if (!await source.parent.exists()) {
      throw FileSystemException(
        'Document directory does not exist',
        source.parent.path,
      );
    }
    return withDirectoryLock(
      source.parent,
      () => _exclusive(source, () async {
        final sourceType = await FileSystemEntity.type(
          source.path,
          followLinks: false,
        );
        if (sourceType == FileSystemEntityType.link) {
          throw FileSystemException(
            'Refusing to read a symbolic link',
            source.path,
          );
        }
        if (sourceType != FileSystemEntityType.file) {
          throw FileSystemException(
            'Document file does not exist',
            source.path,
          );
        }
        return source.readAsBytes();
      }),
    );
  }

  /// Acquires a directory-scoped advisory file lock. The lock file remains in
  /// place so all processes lock the same object; uncooperative external
  /// filesystem writers can still race this Dart-level coordination.
  Future<T> withDirectoryLock<T>(
    Directory directory,
    Future<T> Function() action,
  ) async {
    if (!await directory.exists()) await directory.create(recursive: true);
    final canonicalDirectory = await directory.resolveSymbolicLinks();
    final key = _pathKey(canonicalDirectory);
    final held =
        Zone.current[_heldDirectoryLocksKey] as Set<String>? ?? const {};
    if (held.contains(key)) return action();

    final previous = _directoryPending[key] ?? Future<void>.value();
    final released = Completer<void>();
    _directoryPending[key] = released.future;
    await previous;
    try {
      final lockPath = _paths.join(
        canonicalDirectory,
        documentAppStorageLockName,
      );
      final lockType = await FileSystemEntity.type(
        lockPath,
        followLinks: false,
      );
      if (lockType == FileSystemEntityType.link ||
          lockType == FileSystemEntityType.directory) {
        throw FileSystemException('Unsafe storage coordination file', lockPath);
      }
      final handle = await File(lockPath).open(mode: FileMode.append);
      var locked = false;
      try {
        await handle.lock(FileLock.blockingExclusive);
        locked = true;
        return await runZoned(
          action,
          zoneValues: {
            _heldDirectoryLocksKey: {...held, key},
          },
        );
      } finally {
        if (locked) await handle.unlock();
        await handle.close();
      }
    } finally {
      released.complete();
      if (identical(_directoryPending[key], released.future)) {
        _directoryPending.remove(key);
      }
    }
  }

  /// Acquires path locks in a stable order to avoid lock-order deadlocks.
  Future<T> withExclusiveFiles<T>(
    Iterable<File> files,
    Future<T> Function() action,
  ) {
    final keys = files.map((file) => _pathKey(file.path)).toSet().toList()
      ..sort();
    return _withPathKeys(keys, 0, action);
  }

  Future<bool> recover(
    File target, {
    FutureOr<void> Function(File)? validate,
    Directory? coordinationDirectory,
  }) async {
    if (!await target.parent.exists()) return false;
    return withDirectoryLock(
      coordinationDirectory ?? target.parent,
      () => _exclusive(target, () => _recover(target, validate)),
    );
  }

  Future<bool> _recover(
    File target,
    FutureOr<void> Function(File)? validate,
  ) async {
    if (await FileSystemEntity.type(target.path, followLinks: false) ==
        FileSystemEntityType.link) {
      throw FileSystemException(
        'Refusing a symbolic link in an atomic save',
        target.path,
      );
    }

    final targetPath = await _canonicalTargetPath(target);
    final transactions = <_OwnedTransaction>[];
    for (final storage in await AppStorageNamespace.findOwned(target.parent)) {
      final operations = Directory(
        _paths.join(storage.path, _operationsDirectoryName),
      );
      final operationsType = await FileSystemEntity.type(
        operations.path,
        followLinks: false,
      );
      if (operationsType == FileSystemEntityType.notFound) continue;
      if (operationsType != FileSystemEntityType.directory) {
        throw FileSystemException(
          'Unsafe atomic operation directory',
          operations.path,
        );
      }
      await for (final entity in operations.list(followLinks: false)) {
        if (await FileSystemEntity.type(entity.path, followLinks: false) !=
            FileSystemEntityType.directory) {
          continue;
        }
        final transaction = await _readTransaction(
          Directory(entity.path),
          targetPath,
        );
        if (transaction != null) transactions.add(transaction);
      }
    }

    if (transactions.isEmpty) return false;
    if (transactions.length > 1 && !await _valid(target, validate)) {
      throw FileSystemException(
        'Multiple owned atomic operations require manual recovery',
        target.path,
      );
    }

    var recovered = false;
    for (final transaction in transactions) {
      recovered =
          await _recoverTransaction(target, transaction, validate) || recovered;
    }
    return recovered;
  }

  Future<bool> _recoverTransaction(
    File target,
    _OwnedTransaction transaction,
    FutureOr<void> Function(File)? validate,
  ) async {
    final temporaryType = await _ownedFileType(transaction.payload);
    final backupType = await _ownedFileType(transaction.backup);
    final hasTemporary = temporaryType == FileSystemEntityType.file;
    final hasBackup = backupType == FileSystemEntityType.file;

    if (await _valid(target, validate)) {
      await _cleanupTransaction(transaction);
      return false;
    }

    if (hasBackup && await _valid(transaction.backup, validate)) {
      final restore = transaction.restore;
      final restoreType = await _ownedFileType(restore);
      if (restoreType == FileSystemEntityType.file) await restore.delete();
      await transaction.backup.copy(restore.path);
      await _flush(restore);
      await validate?.call(restore);
      await restore.rename(target.path);
      await _cleanupTransaction(transaction);
      return true;
    }

    if (!hasBackup &&
        await FileSystemEntity.type(target.path, followLinks: false) ==
            FileSystemEntityType.notFound) {
      if (hasTemporary && await _valid(transaction.payload, validate)) {
        await transaction.payload.rename(target.path);
        await _cleanupTransaction(transaction);
        return true;
      }
      // An interrupted first import has no original to recover. Its partial
      // payload is owned by this transaction and is safe to discard.
      await _cleanupTransaction(transaction);
      return false;
    }

    throw FileSystemException(
      'No valid file available for owned transaction recovery',
      target.path,
    );
  }

  Future<_OwnedTransaction> _newTransaction(File target) async {
    final storage = await AppStorageNamespace.ensure(target.parent);
    final operations = Directory(
      _paths.join(storage.path, _operationsDirectoryName),
    );
    final operationsType = await FileSystemEntity.type(
      operations.path,
      followLinks: false,
    );
    if (operationsType == FileSystemEntityType.link ||
        (operationsType != FileSystemEntityType.notFound &&
            operationsType != FileSystemEntityType.directory)) {
      throw FileSystemException(
        'Unsafe atomic operation directory',
        operations.path,
      );
    }
    if (operationsType == FileSystemEntityType.notFound) {
      await operations.create(recursive: false);
    }

    final targetPath = await _canonicalTargetPath(target);
    for (var attempt = 0; attempt < 8; attempt++) {
      final id = _newOperationId();
      final directory = Directory(_paths.join(operations.path, id));
      try {
        await directory.create(recursive: false);
      } on FileSystemException {
        continue;
      }
      final manifest = File(
        _paths.join(directory.path, _transactionManifestName),
      );
      try {
        await manifest.create(exclusive: true);
        await manifest.writeAsString(
          jsonEncode({
            'format': _transactionFormat,
            'version': 1,
            'id': id,
            'target': targetPath,
          }),
          flush: true,
        );
        return _OwnedTransaction(directory: directory);
      } on FileSystemException {
        // An incomplete operation directory is retained as ambiguous data.
      }
    }
    throw FileSystemException(
      'Unable to reserve a unique atomic operation directory',
      operations.path,
    );
  }

  Future<_OwnedTransaction?> _readTransaction(
    Directory directory,
    String targetPath,
  ) async {
    final id = _paths.basename(directory.path);
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(id) ||
        await FileSystemEntity.type(directory.path, followLinks: false) !=
            FileSystemEntityType.directory) {
      return null;
    }
    final manifest = File(
      _paths.join(directory.path, _transactionManifestName),
    );
    if (await FileSystemEntity.type(manifest.path, followLinks: false) !=
        FileSystemEntityType.file) {
      return null;
    }
    try {
      final value = jsonDecode(await manifest.readAsString());
      if (value is! Map ||
          value['format'] != _transactionFormat ||
          value['version'] != 1 ||
          value['id'] != id ||
          !_samePath(value['target'], targetPath)) {
        return null;
      }
      return _OwnedTransaction(directory: directory);
    } on FormatException {
      // Unknown or incomplete manifests do not prove ownership.
      return null;
    }
  }

  Future<void> _cleanupTransaction(_OwnedTransaction transaction) async {
    final entries = await transaction.directory
        .list(followLinks: false)
        .toList();
    const known = {
      _transactionManifestName,
      _payloadName,
      _backupName,
      _restoreName,
    };
    if (entries.any((entry) => !known.contains(_paths.basename(entry.path)))) {
      return;
    }
    for (final file in [
      transaction.payload,
      transaction.backup,
      transaction.restore,
    ]) {
      final type = await FileSystemEntity.type(file.path, followLinks: false);
      if (type == FileSystemEntityType.notFound) continue;
      if (type != FileSystemEntityType.file) return;
      try {
        await file.delete();
      } on FileSystemException {
        return;
      }
    }
    final manifest = File(
      _paths.join(transaction.directory.path, _transactionManifestName),
    );
    final manifestType = await FileSystemEntity.type(
      manifest.path,
      followLinks: false,
    );
    if (manifestType == FileSystemEntityType.file) {
      try {
        await manifest.delete();
      } on FileSystemException {
        return;
      }
    } else if (manifestType != FileSystemEntityType.notFound) {
      return;
    }
    try {
      await transaction.directory.delete();
    } on FileSystemException {
      return;
    }
    final operations = transaction.directory.parent;
    if (await operations.exists() &&
        await operations.list(followLinks: false).isEmpty) {
      try {
        await operations.delete();
      } on FileSystemException {
        return;
      }
    }
    await AppStorageNamespace.removeIfEmpty(operations.parent);
  }

  Future<FileSystemEntityType> _ownedFileType(File file) async {
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type == FileSystemEntityType.link) {
      throw FileSystemException(
        'Refusing a symbolic link in an atomic save',
        file.path,
      );
    }
    if (type != FileSystemEntityType.notFound &&
        type != FileSystemEntityType.file) {
      throw FileSystemException('Unsafe atomic recovery artifact', file.path);
    }
    return type;
  }

  Future<String> _canonicalTargetPath(File target) async {
    final parent = await target.parent.resolveSymbolicLinks();
    return _paths.normalize(_paths.join(parent, _paths.basename(target.path)));
  }

  String _newOperationId() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  bool _samePath(Object? left, String right) {
    if (left is! String) return false;
    return _pathKey(left) == _pathKey(right);
  }

  Future<bool> _valid(
    File file,
    FutureOr<void> Function(File)? validate,
  ) async {
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type == FileSystemEntityType.link) {
      throw FileSystemException(
        'Refusing a symbolic link in an atomic save',
        file.path,
      );
    }
    if (type != FileSystemEntityType.file) return false;
    try {
      await validate?.call(file);
      return true;
    } on FileSystemException {
      rethrow; // An inaccessible file is not evidence of corrupt content.
    } catch (_) {
      return false;
    }
  }

  Future<void> _flush(File file) async {
    final handle = await file.open(mode: FileMode.append);
    try {
      await handle.flush();
    } finally {
      await handle.close();
    }
  }

  Future<T> _exclusive<T>(File target, Future<T> Function() action) =>
      _withPathKeys([_pathKey(target.path)], 0, action);

  Future<T> _withPathKeys<T>(
    List<String> keys,
    int index,
    Future<T> Function() action,
  ) async {
    if (index == keys.length) return action();
    final key = keys[index];
    final previous = _pending[key] ?? Future<void>.value();
    final released = Completer<void>();
    _pending[key] = released.future;
    await previous;
    try {
      return await _withPathKeys(keys, index + 1, action);
    } finally {
      released.complete();
      if (identical(_pending[key], released.future)) _pending.remove(key);
    }
  }

  static String _pathKey(String value) {
    final normalized = _paths.normalize(_paths.absolute(value));
    return Platform.isWindows ? normalized.toLowerCase() : normalized;
  }

  static path.Context get _paths => path.Context(
    style: Platform.isWindows ? path.Style.windows : path.Style.posix,
  );
}

final class _OwnedTransaction {
  const _OwnedTransaction({required this.directory});

  final Directory directory;

  File get payload =>
      File(AtomicFileWriter._paths.join(directory.path, _payloadName));

  File get backup =>
      File(AtomicFileWriter._paths.join(directory.path, _backupName));

  File get restore =>
      File(AtomicFileWriter._paths.join(directory.path, _restoreName));
}

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as path;

/// Stable advisory lock shared by cooperating DocumentApp processes.
const documentAppStorageLockName = '.documentapp-operation.lock';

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
    await withDirectoryLock(target.parent, () {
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

        final temporary = File('${target.path}.tmp');
        final backup = File('${target.path}.bak');
        try {
          await temporary.writeAsBytes(snapshot, flush: true);
          await validate?.call(temporary);
          if (targetType != FileSystemEntityType.notFound) {
            await target.copy(backup.path);
            await _flush(backup);
          }
          await temporary.rename(target.path);
        } catch (_) {
          await _remove(temporary);
          // Preserve the original exception. Keep the backup if recovery fails.
          if (await backup.exists()) {
            try {
              await _recover(target, validate);
            } catch (_) {}
          }
          rethrow;
        }
        // A cleanup failure after commit must not turn a successful save into
        // a failed save. Recovery recognizes a valid committed target next time.
        await _remove(backup);
      });
    });
  }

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
  }) async {
    if (!await target.parent.exists()) return false;
    return withDirectoryLock(
      target.parent,
      () => _exclusive(target, () => _recover(target, validate)),
    );
  }

  Future<bool> _recover(
    File target,
    FutureOr<void> Function(File)? validate,
  ) async {
    final temporary = File('${target.path}.tmp');
    final backup = File('${target.path}.bak');
    for (final file in [target, temporary, backup]) {
      if (await FileSystemEntity.type(file.path, followLinks: false) ==
          FileSystemEntityType.link) {
        throw FileSystemException(
          'Refusing a symbolic link in an atomic save',
          file.path,
        );
      }
    }
    final hasBackup = await backup.exists();
    final hasTemporary = await temporary.exists();
    if (!hasBackup && !hasTemporary) return false;
    if (await _valid(target, validate)) {
      await _remove(temporary);
      await _remove(backup);
      return false;
    }
    if (hasBackup && await _valid(backup, validate)) {
      await backup.copy(temporary.path);
      await _flush(temporary);
      await validate?.call(temporary);
      await temporary.rename(target.path);
      await _remove(backup);
      return true;
    }
    if (!hasBackup &&
        !await target.exists() &&
        hasTemporary &&
        await _valid(temporary, validate)) {
      await temporary.rename(target.path);
      return true;
    }
    throw FileSystemException(
      'No valid file available for recovery',
      target.path,
    );
  }

  Future<bool> _valid(
    File file,
    FutureOr<void> Function(File)? validate,
  ) async {
    if (!await file.exists()) return false;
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

  Future<void> _remove(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Leave artifacts for the next recovery attempt.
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

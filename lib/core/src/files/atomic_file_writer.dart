import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// Stages and validates bytes before replacing a file. Operations on the same
/// path are serialized in this isolate, including across writer instances.
final class AtomicFileWriter {
  const AtomicFileWriter();

  static final _pending = <String, Future<void>>{};

  Future<void> write(
    File target,
    List<int> bytes, {
    FutureOr<void> Function(File)? validate,
  }) {
    // The caller may keep editing its buffer while the write is queued.
    final snapshot = Uint8List.fromList(bytes);
    return _exclusive(target, () async {
      await _recover(target, validate);
      final temporary = File('${target.path}.tmp');
      final backup = File('${target.path}.bak');
      await target.parent.create(recursive: true);
      try {
        await temporary.writeAsBytes(snapshot, flush: true);
        await validate?.call(temporary);
        if (await target.exists()) {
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
      // A cleanup failure after commit must not turn a successful save into a
      // failed save. Recovery recognizes a valid committed target next time.
      await _remove(backup);
    });
  }

  /// Retains a valid target (including a completed save with stale backup).
  /// Otherwise restores a valid backup, or a staged first save when no backup
  /// exists. Unrecoverable artifacts are retained for manual recovery.
  Future<bool> recover(
    File target, {
    FutureOr<void> Function(File)? validate,
  }) => _exclusive(target, () => _recover(target, validate));

  Future<bool> _recover(
    File target,
    FutureOr<void> Function(File)? validate,
  ) async {
    final temporary = File('${target.path}.tmp');
    final backup = File('${target.path}.bak');
    for (final path in [target.path, temporary.path, backup.path]) {
      if (await FileSystemEntity.type(path, followLinks: false) ==
          FileSystemEntityType.link) {
        throw FileSystemException(
          'Refusing a symbolic link in an atomic save',
          path,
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

  Future<T> _exclusive<T>(File target, Future<T> Function() action) async {
    final key = target.absolute.uri.normalizePath().toFilePath();
    final previous = _pending[key] ?? Future<void>.value();
    final completed = Completer<void>();
    _pending[key] = completed.future;
    await previous;
    try {
      return await action();
    } finally {
      completed.complete();
      if (identical(_pending[key], completed.future)) _pending.remove(key);
    }
  }
}

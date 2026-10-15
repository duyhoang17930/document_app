import 'dart:io';

/// Writes a file through a sibling temporary file and keeps a backup until the
/// final rename succeeds. This protects the original from partial writes.
final class AtomicFileWriter {
  const AtomicFileWriter();

  Future<void> write(File target, List<int> bytes) async {
    final temporary = File(
      '${target.path}.tmp-${DateTime.now().microsecondsSinceEpoch}',
    );
    final backup = File('${target.path}.bak');

    try {
      await target.parent.create(recursive: true);
      await temporary.writeAsBytes(bytes, flush: true);
      if (await target.exists()) {
        await target.copy(backup.path);
        await target.delete();
      }
      await temporary.rename(target.path);
      if (await backup.exists()) {
        await backup.delete();
      }
    } catch (_) {
      if (await temporary.exists()) {
        await temporary.delete();
      }
      if (await backup.exists() && !await target.exists()) {
        await backup.rename(target.path);
      }
      rethrow;
    }
  }

  Future<bool> recover(File target) async {
    final backup = File('${target.path}.bak');
    if (!await backup.exists()) return false;
    await backup.copy(target.path);
    await backup.delete();
    return true;
  }
}

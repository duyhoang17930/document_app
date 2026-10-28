import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as path;

/// Owns private, same-filesystem storage directories next to app data.
///
/// The directory name alone is never treated as proof of ownership. A marker
/// binds each namespace to its canonical parent; unknown files/directories that
/// occupy a candidate name are left untouched and another candidate is used.
abstract final class AppStorageNamespace {
  static const directoryPrefix = '.documentapp-storage-v1';
  static const _markerName = '.documentapp-storage-owner.json';
  static const _format = 'documentapp.storage.v1';

  static final _paths = path.Context(
    style: Platform.isWindows ? path.Style.windows : path.Style.posix,
  );

  static Future<List<Directory>> findOwned(Directory parent) async {
    if (!await parent.exists()) return const [];
    final canonicalParent = await parent.resolveSymbolicLinks();
    final candidates = <Directory>[];
    await for (final entity in parent.list(followLinks: false)) {
      final name = _paths.basename(entity.path);
      if (!_isCandidateName(name)) continue;
      if (await FileSystemEntity.type(entity.path, followLinks: false) !=
          FileSystemEntityType.directory) {
        continue;
      }
      final directory = Directory(entity.path);
      final canonicalDirectory = await directory.resolveSymbolicLinks();
      final marker = File(_paths.join(directory.path, _markerName));
      if (await FileSystemEntity.type(marker.path, followLinks: false) !=
          FileSystemEntityType.file) {
        continue;
      }
      try {
        final value = jsonDecode(await marker.readAsString());
        if (value is! Map ||
            value['format'] != _format ||
            value['version'] != 1 ||
            !_samePath(value['parent'], canonicalParent) ||
            !_samePath(value['directory'], canonicalDirectory)) {
          continue;
        }
        candidates.add(directory);
      } on FormatException {
        // An incomplete or unknown marker does not establish ownership.
      }
    }
    candidates.sort((left, right) => left.path.compareTo(right.path));
    return candidates;
  }

  static Future<Directory> ensure(Directory parent) async {
    await parent.create(recursive: true);
    final owned = await findOwned(parent);
    if (owned.isNotEmpty) return owned.first;

    final canonicalParent = await parent.resolveSymbolicLinks();
    for (var index = 0; index < 10000; index++) {
      final name = index == 0 ? directoryPrefix : '$directoryPrefix-$index';
      final directory = Directory(_paths.join(canonicalParent, name));
      if (await FileSystemEntity.type(directory.path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        continue;
      }
      try {
        await directory.create(recursive: false);
      } on FileSystemException {
        // A concurrent or external creator owns the occupied path. Try the
        // next namespace without inspecting or removing its contents.
        continue;
      }

      final canonicalDirectory = await directory.resolveSymbolicLinks();
      final marker = File(_paths.join(directory.path, _markerName));
      try {
        await marker.create(exclusive: true);
        await marker.writeAsString(
          jsonEncode({
            'format': _format,
            'version': 1,
            'parent': canonicalParent,
            'directory': canonicalDirectory,
          }),
          flush: true,
        );
        return directory;
      } on FileSystemException {
        // Keep an incomplete namespace for inspection; never recursively
        // remove a directory whose ownership marker did not commit.
      }
    }
    throw FileSystemException(
      'No private storage namespace is available',
      canonicalParent,
    );
  }

  /// Removes only a verified namespace containing its ownership marker alone.
  static Future<void> removeIfEmpty(Directory directory) async {
    if (await FileSystemEntity.type(directory.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      return;
    }
    final owned = await findOwned(directory.parent);
    if (!owned.any((entry) => _samePath(entry.path, directory.path))) return;
    final entries = await directory.list(followLinks: false).toList();
    if (entries.length != 1 ||
        _paths.basename(entries.single.path) != _markerName ||
        await FileSystemEntity.type(entries.single.path, followLinks: false) !=
            FileSystemEntityType.file) {
      return;
    }
    await File(entries.single.path).delete();
    await directory.delete();
  }

  static bool _isCandidateName(String name) =>
      name == directoryPrefix ||
      RegExp('^${RegExp.escape(directoryPrefix)}-[1-9][0-9]*\$').hasMatch(name);

  static bool _samePath(Object? left, String right) =>
      left is String && _pathKey(left) == _pathKey(right);

  static String _pathKey(String value) {
    final normalized = _paths.normalize(_paths.absolute(value));
    return Platform.isWindows ? normalized.toLowerCase() : normalized;
  }
}

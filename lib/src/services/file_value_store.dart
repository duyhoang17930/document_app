import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'package:document_app/core/document_app_core.dart';

/// Stores small app preferences in the platform app-support directory.
///
/// The settings repository owns serialization and validation; this class only
/// provides the durable value boundary used by that repository.
final class FileValueStore implements SecureValueStore {
  Future<File> _file() async {
    final directory = await getApplicationSupportDirectory();
    await directory.create(recursive: true);
    return File('${directory.path}${Platform.pathSeparator}settings.json');
  }

  @override
  Future<String?> read(String key) async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      return await file.readAsString();
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    final file = await _file();
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(value, flush: true);
    if (await file.exists()) await file.delete();
    await temporary.rename(file.path);
  }

  @override
  Future<void> delete(String key) async {
    try {
      final file = await _file();
      if (await file.exists()) await file.delete();
    } on Object {
      // Preference cleanup is best effort and must not crash the app.
    }
  }
}

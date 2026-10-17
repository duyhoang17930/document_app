import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import 'package:document_app/core/document_app_core.dart';

/// Only parts touched by an edit, without recompressing or copying the archive.
class OoxmlChanges {
  OoxmlChanges(this.before, this.after);
  final Map<String, Uint8List?> before;
  final Map<String, Uint8List?> after;
  bool get isEmpty => before.isEmpty;
}

class OoxmlPackage {
  OoxmlPackage._(this._parts);

  final Map<String, Uint8List> _parts;
  final Set<String> _changedParts = <String>{};

  static OoxmlPackage open(
    List<int> bytes, {
    int maxEntries = 20_000,
    int maxPartBytes = 50 * 1024 * 1024,
    int maxTotalBytes = 250 * 1024 * 1024,
  }) {
    final archive = ZipDecoder().decodeBytes(bytes);
    if (archive.length > maxEntries) {
      throw const FileTooLargeFailure(0);
    }
    final parts = <String, Uint8List>{};
    var totalBytes = 0;
    for (final file in archive) {
      final name = _validateEntryName(file.name);
      if (file.isSymbolicLink) {
        throw const CorruptFileFailure();
      }
      final content = file.isFile
          ? file.readBytes() ?? Uint8List(0)
          : Uint8List(0);
      if (content.length > maxPartBytes ||
          totalBytes + content.length > maxTotalBytes) {
        throw FileTooLargeFailure(totalBytes + content.length);
      }
      totalBytes += content.length;
      parts[name] = Uint8List.fromList(content);
    }
    return OoxmlPackage._(parts);
  }

  Map<String, Uint8List?>? _recording;

  void _record(String name) {
    final recording = _recording;
    if (recording != null && !recording.containsKey(name)) {
      // Part buffers are replaced, never mutated in place.
      recording[name] = _parts[name];
    }
  }

  OoxmlChanges captureChanges(void Function() mutation) {
    if (_recording != null) throw StateError('Nested OOXML edit');
    final before = <String, Uint8List?>{};
    _recording = before;
    try {
      mutation();
      return OoxmlChanges(before, {
        for (final name in before.keys) name: _parts[name],
      });
    } catch (_) {
      restoreParts(before);
      rethrow;
    } finally {
      _recording = null;
    }
  }

  void restoreParts(Map<String, Uint8List?> parts) {
    for (final entry in parts.entries) {
      if (entry.value == null) {
        _parts.remove(entry.key);
      } else {
        _parts[entry.key] = entry.value!;
      }
      _changedParts.add(entry.key);
    }
    _revision++;
  }

  int _revision = 0;
  int get revision => _revision;

  Iterable<String> get partNames => _parts.keys;

  Iterable<String> get changedPartNames => _changedParts;

  Uint8List partBytes(String name) {
    final bytes = _parts[name];
    if (bytes == null) throw NotFoundFailure(name);
    return Uint8List.fromList(bytes);
  }

  XmlDocument readXml(String name) {
    return XmlDocument.parse(utf8.decode(partBytes(name)));
  }

  void patchXml(String name, void Function(XmlDocument document) patch) {
    final document = readXml(name);
    patch(document);
    _record(name);
    _parts[name] = Uint8List.fromList(
      utf8.encode(document.toXmlString(pretty: false)),
    );
    _changedParts.add(name);
    _revision++;
  }

  void addPart(String name, List<int> bytes) {
    final validated = _validateEntryName(name);
    if (_parts.containsKey(validated)) {
      throw StateError('OOXML part already exists: $validated');
    }
    _record(validated);
    _parts[validated] = Uint8List.fromList(bytes);
    _changedParts.add(validated);
    _revision++;
  }

  /// Removes an OOXML part while keeping the rest of the package untouched.
  ///
  /// Spreadsheet editing uses this for deleting a worksheet. Relationships
  /// and workbook metadata are patched by the owning engine before the file is
  /// saved.
  void removePart(String name) {
    final validated = _validateEntryName(name);
    if (!_parts.containsKey(validated)) return;
    _record(validated);
    _parts.remove(validated);
    _changedParts.add(validated);
    _revision++;
  }

  /// Replaces a part after an owner has performed a multi-document XML edit.
  void replacePart(String name, List<int> bytes) {
    final validated = _validateEntryName(name);
    if (!_parts.containsKey(validated)) throw NotFoundFailure(validated);
    _record(validated);
    _parts[validated] = Uint8List.fromList(bytes);
    _changedParts.add(validated);
    _revision++;
  }

  Uint8List encode() {
    final archive = Archive();
    for (final entry in _parts.entries) {
      archive.addFile(ArchiveFile.bytes(entry.key, entry.value));
    }
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  static String _validateEntryName(String rawName) {
    final name = rawName.replaceAll('\\', '/');
    final segments = name.split('/');
    if (name.startsWith('/') ||
        name.contains(':') ||
        segments.any((segment) => segment == '..')) {
      throw const CorruptFileFailure();
    }
    if (name.isEmpty ||
        segments.any(
          (segment) => segment.isEmpty && segment != segments.last,
        )) {
      throw const CorruptFileFailure();
    }
    return name;
  }
}

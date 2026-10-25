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

/// Parts are copy-on-write inside OoxmlPackage. Keep history snapshots opaque
/// so large embedded images can be shared safely instead of copied per edit.
final class OoxmlSnapshot {
  OoxmlSnapshot._(Map<String, Uint8List> parts)
    : _parts = Map.unmodifiable(parts);
  final Map<String, Uint8List> _parts;
}

/// Optional local failure details; validation still throws the original type.
class OoxmlOpenDiagnostics {
  String? code, part;
  int? limit, measured;
  void _failure(String value, {String? name, int? maximum, int? actual}) {
    code = value;
    part = name;
    limit = maximum;
    measured = actual;
  }

  void _clear() {
    code = part = null;
    limit = measured = null;
  }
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
    bool verify = false,
    OoxmlOpenDiagnostics? diagnostics,
  }) {
    diagnostics?._failure('zip-decode');
    final archive = ZipDecoder().decodeBytes(bytes);
    diagnostics?._clear();
    if (archive.length > maxEntries) {
      diagnostics?._failure(
        'resource-limit',
        maximum: maxEntries,
        actual: archive.length,
      );
      throw const FileTooLargeFailure(0);
    }
    final parts = <String, Uint8List>{};
    var totalBytes = 0;
    for (final file in archive) {
      diagnostics?._failure('unsafe-entry');
      final name = _validateEntryName(file.name);
      diagnostics?._clear();
      if (file.isSymbolicLink) {
        diagnostics?._failure('unsafe-entry');
        throw const CorruptFileFailure();
      }
      if (file.size > maxPartBytes || totalBytes + file.size > maxTotalBytes) {
        diagnostics?._failure(
          'resource-limit',
          name: name,
          maximum: file.size > maxPartBytes ? maxPartBytes : maxTotalBytes,
          actual: file.size > maxPartBytes ? file.size : totalBytes + file.size,
        );
        throw FileTooLargeFailure(totalBytes + file.size);
      }
      diagnostics?._failure('zip-decode', name: name);
      final content = file.isFile
          ? file.readBytes() ?? Uint8List(0)
          : Uint8List(0);
      diagnostics?._clear();
      if (content.length > maxPartBytes ||
          totalBytes + content.length > maxTotalBytes) {
        diagnostics?._failure(
          'resource-limit',
          name: name,
          maximum: content.length > maxPartBytes ? maxPartBytes : maxTotalBytes,
          actual: content.length > maxPartBytes
              ? content.length
              : totalBytes + content.length,
        );
        throw FileTooLargeFailure(totalBytes + content.length);
      }
      totalBytes += content.length;
      // archive 4.x does not currently enforce CRC through decodeBytes' verify
      // argument. Validate actual payloads explicitly before committing saves.
      if (verify && file.isFile && getCrc32(content) != file.crc32) {
        diagnostics?._failure('crc-mismatch', name: name);
        throw const CorruptFileFailure();
      }
      parts[name] = content;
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

  int get uncompressedBytes => _parts.values.fold(0, (n, b) => n + b.length);

  Iterable<String> get changedPartNames => _changedParts;

  OoxmlSnapshot snapshot() => OoxmlSnapshot._(_parts);

  void restore(OoxmlSnapshot snapshot) {
    final restored = snapshot._parts;
    _changedParts.addAll(_parts.keys);
    _changedParts.addAll(restored.keys);
    _parts
      ..clear()
      ..addAll(restored);
    _revision++;
  }

  Uint8List partBytes(String name) {
    final bytes = _parts[name];
    if (bytes == null) throw NotFoundFailure(name);
    return Uint8List.fromList(bytes);
  }

  /// Read-only view for renderers that retain media bytes as package-owned
  /// data. Callers must not mutate the returned buffer.
  Uint8List partBytesView(String name) {
    final bytes = _parts[name];
    if (bytes == null) throw NotFoundFailure(name);
    return bytes;
  }

  XmlDocument readXml(String name) {
    final bytes = partBytesView(name);
    if (bytes.length >= 2 &&
        ((bytes[0] == 0xff && bytes[1] == 0xfe) ||
            (bytes[0] == 0xfe && bytes[1] == 0xff) ||
            (bytes[0] == 0 && bytes[1] == 0x3c) ||
            (bytes[0] == 0x3c && bytes[1] == 0))) {
      final little = bytes[0] == 0xff || bytes[0] == 0x3c;
      final bom = bytes[0] == 0xff || bytes[0] == 0xfe;
      if (bytes.length.isOdd) throw const CorruptFileFailure();
      final data = ByteData.sublistView(bytes);
      return XmlDocument.parse(
        String.fromCharCodes([
          for (var i = bom ? 2 : 0; i < bytes.length; i += 2)
            data.getUint16(i, little ? Endian.little : Endian.big),
        ]),
      );
    }
    return XmlDocument.parse(utf8.decode(bytes));
  }

  void patchXml(String name, void Function(XmlDocument document) patch) {
    final document = readXml(name);
    patch(document);
    _record(name);
    for (final declaration in document.children.whereType<XmlDeclaration>()) {
      declaration.encoding = 'UTF-8';
    }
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

  void setPart(String name, List<int> bytes) {
    final validated = _validateEntryName(name);
    _parts[validated] = Uint8List.fromList(bytes);
    _changedParts.add(validated);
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

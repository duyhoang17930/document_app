import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

final class SavedSignature {
  const SavedSignature({
    required this.id,
    required this.name,
    required this.bytes,
    required this.createdAt,
  });

  final String id;
  final String name;
  final Uint8List bytes;
  final DateTime createdAt;

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'png': base64Encode(bytes),
    'createdAt': createdAt.toIso8601String(),
  };

  static SavedSignature? fromJson(Object? value) {
    if (value is! Map) return null;
    final id = value['id'];
    final name = value['name'];
    final encoded = value['png'];
    final createdAt = value['createdAt'];
    if (id is! String || name is! String || encoded is! String) return null;
    try {
      return SavedSignature(
        id: id,
        name: name,
        bytes: Uint8List.fromList(base64Decode(encoded)),
        createdAt:
            DateTime.tryParse(createdAt as String? ?? '') ?? DateTime.now(),
      );
    } on Object {
      return null;
    }
  }
}

/// Offline local storage for reusable handwritten signature appearances.
///
/// Signatures are PNG appearance assets, not cryptographic PDF signatures and
/// are never uploaded. The directory provider is injectable for deterministic
/// tests without touching the device application directory.
final class LocalSignatureRepository {
  LocalSignatureRepository({Future<Directory> Function()? directoryProvider})
    : _directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  static const _fileName = 'saved-signatures.json';

  final Future<Directory> Function() _directoryProvider;

  Future<List<SavedSignature>> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return const [];
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return const [];
      return [
        for (final value in decoded)
          if (SavedSignature.fromJson(value) case final signature?) signature,
      ];
    } on Object {
      return const [];
    }
  }

  Future<SavedSignature> save(Uint8List bytes, {String? name}) async {
    if (bytes.isEmpty) throw ArgumentError.value(bytes, 'bytes');
    final now = DateTime.now();
    final signature = SavedSignature(
      id: '${now.microsecondsSinceEpoch}-${bytes.length}',
      name: name?.trim().isNotEmpty == true
          ? name!.trim()
          : 'Signature ${now.day}/${now.month}/${now.year}',
      bytes: Uint8List.fromList(bytes),
      createdAt: now,
    );
    final signatures = [...await load()]..insert(0, signature);
    await _write(signatures);
    return signature;
  }

  Future<void> delete(String id) async {
    final signatures = [...await load()]
      ..removeWhere((signature) => signature.id == id);
    await _write(signatures);
  }

  Future<File> _file() async {
    final directory = await _directoryProvider();
    await directory.create(recursive: true);
    return File('${directory.path}${Platform.pathSeparator}$_fileName');
  }

  Future<void> _write(List<SavedSignature> signatures) async {
    final file = await _file();
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(
      jsonEncode([for (final signature in signatures) signature.toJson()]),
      flush: true,
    );
    if (await file.exists()) await file.delete();
    await temporary.rename(file.path);
  }
}

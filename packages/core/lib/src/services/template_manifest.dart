import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

final class TemplateManifestEntry {
  const TemplateManifestEntry({
    required this.id,
    required this.version,
    required this.name,
    required this.downloadUri,
    required this.sha256,
  });

  final String id;
  final String version;
  final String name;
  final Uri downloadUri;
  final String sha256;
}

final class TemplateManifest {
  const TemplateManifest({required this.version, required this.entries});

  final String version;
  final List<TemplateManifestEntry> entries;
}

abstract interface class TemplateManifestSource {
  Future<TemplateManifest> fetch();
}

abstract interface class TemplateCache {
  Future<TemplateManifest?> read();

  Future<void> write(TemplateManifest manifest);
}

final class ValidatedTemplateCache {
  const ValidatedTemplateCache(this.cache);

  final TemplateCache cache;

  Future<TemplateManifest?> read() => cache.read();

  Future<void> write(TemplateManifest manifest) => cache.write(manifest);

  bool acceptsBytes({required Uint8List bytes, required String sha256}) {
    if (bytes.isEmpty || sha256.trim().isEmpty) return false;
    return crypto.sha256.convert(bytes).toString().toLowerCase() ==
        sha256.trim().toLowerCase();
  }
}

import 'dart:typed_data';

enum CloudProvider { googleDrive, dropbox }

final class CloudFileReference {
  const CloudFileReference({
    required this.id,
    required this.name,
    required this.provider,
    this.sizeBytes,
    this.mimeType,
  });

  final String id;
  final String name;
  final CloudProvider provider;
  final int? sizeBytes;
  final String? mimeType;
}

abstract interface class CloudFileProvider {
  CloudProvider get provider;

  Future<List<CloudFileReference>> list({String? cursor});

  Future<Uint8List> download(CloudFileReference file);

  Future<CloudFileReference> upload({
    required String name,
    required Uint8List bytes,
    required String mimeType,
  });
}

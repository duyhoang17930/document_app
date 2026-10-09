import '../files/document_location.dart';
import 'document_file_type.dart';

class FileItem {
  const FileItem({
    required this.id,
    required this.name,
    required this.type,
    required this.location,
    required this.sizeBytes,
    required this.modifiedAt,
    this.lastOpenedAt,
    this.isFavorite = false,
    this.folderId,
  });

  final String id;
  final String name;
  final DocumentFileType type;
  final DocumentLocation location;
  final int sizeBytes;
  final DateTime modifiedAt;
  final DateTime? lastOpenedAt;
  final bool isFavorite;
  final String? folderId;

  FileItem copyWith({
    String? name,
    DocumentLocation? location,
    int? sizeBytes,
    DateTime? modifiedAt,
    DateTime? lastOpenedAt,
    bool? isFavorite,
    String? folderId,
  }) {
    return FileItem(
      id: id,
      name: name ?? this.name,
      type: type,
      location: location ?? this.location,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      modifiedAt: modifiedAt ?? this.modifiedAt,
      lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
      isFavorite: isFavorite ?? this.isFavorite,
      folderId: folderId ?? this.folderId,
    );
  }
}

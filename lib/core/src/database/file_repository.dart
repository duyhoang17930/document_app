import '../models/document_file_type.dart';
import '../models/file_item.dart';

abstract interface class FileRepository {
  Future<List<FileItem>> list({
    String? query,
    DocumentFileType? type,
    String? folderId,
    bool favoritesOnly = false,
  });

  Future<FileItem?> findById(String id);

  Future<void> save(FileItem item);

  Future<void> delete(String id);
}

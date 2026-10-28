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

/// Optional atomic multi-record persistence supported by repositories that
/// can commit a group of items in one database transaction.
abstract interface class BatchFileRepository implements FileRepository {
  Future<void> saveBatch(List<FileItem> items);

  /// Permanently removes rows created by a failed unpublished batch.
  Future<void> discardBatch(List<String> ids);
}

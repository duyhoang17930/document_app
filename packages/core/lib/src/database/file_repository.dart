import '../errors/core_failure.dart';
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

/// A deterministic repository used by tests and by early feature development.
/// The production implementation will use Drift without changing this contract.
final class InMemoryFileRepository implements FileRepository {
  final Map<String, FileItem> _items = <String, FileItem>{};

  @override
  Future<List<FileItem>> list({
    String? query,
    DocumentFileType? type,
    String? folderId,
    bool favoritesOnly = false,
  }) async {
    final normalizedQuery = query?.trim().toLowerCase();
    final result = _items.values
        .where((item) {
          if (type != null && item.type != type) return false;
          if (folderId != null && item.folderId != folderId) return false;
          if (favoritesOnly && !item.isFavorite) return false;
          if (normalizedQuery != null && normalizedQuery.isNotEmpty) {
            return item.name.toLowerCase().contains(normalizedQuery);
          }
          return true;
        })
        .toList(growable: false);

    result.sort((a, b) {
      final aOpened = a.lastOpenedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bOpened = b.lastOpenedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bOpened.compareTo(aOpened);
    });
    return result;
  }

  @override
  Future<FileItem?> findById(String id) async => _items[id];

  @override
  Future<void> save(FileItem item) async {
    if (item.id.trim().isEmpty) {
      throw const CorruptFileFailure();
    }
    _items[item.id] = item;
  }

  @override
  Future<void> delete(String id) async {
    if (_items.remove(id) == null) {
      throw NotFoundFailure(id);
    }
  }
}

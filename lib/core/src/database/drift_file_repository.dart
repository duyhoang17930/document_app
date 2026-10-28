import 'package:drift/drift.dart';

import '../errors/core_failure.dart';
import '../files/document_location.dart';
import '../models/document_file_type.dart';
import '../models/file_item.dart';
import 'document_database.dart';
import 'file_repository.dart';

final class DriftFileRepository implements BatchFileRepository {
  const DriftFileRepository(this.database);

  final DocumentAppDatabase database;

  @override
  Future<List<FileItem>> list({
    String? query,
    DocumentFileType? type,
    String? folderId,
    bool favoritesOnly = false,
  }) async {
    final rows =
        await (database.select(database.documentEntries)..where((row) {
              var predicate = row.deletedAt.isNull();
              if (type != null) {
                predicate &= type == DocumentFileType.zip
                    ? (row.type.equals('zip') |
                          (row.type.equals('unknown') &
                              row.name.lower().like('%.zip')))
                    : row.type.equals(type.name);
              }
              if (folderId != null) predicate &= row.folderId.equals(folderId);
              if (favoritesOnly) predicate &= row.isFavorite.equals(true);
              final normalizedQuery = query?.trim().toLowerCase();
              if (normalizedQuery != null && normalizedQuery.isNotEmpty) {
                predicate &= row.name.lower().contains(normalizedQuery);
              }
              return predicate;
            }))
            .get();

    final items = rows.map(_toFileItem).toList();
    items.sort((left, right) {
      // New imports and generated outputs have not been opened yet. Use their
      // modification time until they have an explicit last-opened timestamp,
      // otherwise they stay behind the first four rows shown on Home.
      final leftActivity = left.lastOpenedAt ?? left.modifiedAt;
      final rightActivity = right.lastOpenedAt ?? right.modifiedAt;
      final byActivity = rightActivity.compareTo(leftActivity);
      if (byActivity != 0) return byActivity;
      // SQLite stores DateTime values at a coarser precision than Dart's
      // clock. Use the import id as a stable newest-first tie-breaker so a
      // document saved in the same second as another one still reaches
      // Recent immediately instead of being ordered alphabetically.
      return right.id.compareTo(left.id);
    });
    return items;
  }

  @override
  Future<FileItem?> findById(String id) async {
    final row =
        await (database.select(
              database.documentEntries,
            )..where((entry) => entry.id.equals(id) & entry.deletedAt.isNull()))
            .getSingleOrNull();
    return row == null ? null : _toFileItem(row);
  }

  @override
  Future<void> save(FileItem item) async {
    if (item.id.trim().isEmpty) throw const CorruptFileFailure();
    await database
        .into(database.documentEntries)
        .insertOnConflictUpdate(_toCompanion(item));
  }

  @override
  Future<void> saveBatch(List<FileItem> items) async {
    if (items.isEmpty) return;
    for (final item in items) {
      if (item.id.trim().isEmpty) throw const CorruptFileFailure();
    }
    await database.transaction(() async {
      for (final item in items) {
        await database
            .into(database.documentEntries)
            .insert(_toCompanion(item));
      }
    });
  }

  @override
  Future<void> discardBatch(List<String> ids) async {
    if (ids.isEmpty) return;
    await database.transaction(() async {
      for (final id in ids) {
        await (database.delete(
          database.documentEntries,
        )..where((entry) => entry.id.equals(id))).go();
      }
    });
  }

  @override
  Future<void> delete(String id) async {
    final changed =
        await (database.update(
              database.documentEntries,
            )..where((entry) => entry.id.equals(id) & entry.deletedAt.isNull()))
            .write(DocumentEntriesCompanion(deletedAt: Value(DateTime.now())));
    if (changed == 0) throw NotFoundFailure(id);
  }

  DocumentEntriesCompanion _toCompanion(FileItem item) {
    final location = item.location;
    final locationKind = switch (location) {
      SandboxLocation() => 'sandbox',
      ExternalLocation() => 'external',
      MissingLocation() => 'missing',
    };
    final locationValue = switch (location) {
      SandboxLocation(:final path) => path,
      ExternalLocation(:final uri) => uri.toString(),
      MissingLocation(:final previousDescription) => previousDescription,
    };
    final grant = location is ExternalLocation ? location.persistedGrant : null;
    return DocumentEntriesCompanion(
      id: Value(item.id),
      name: Value(item.name),
      type: Value(item.type.name),
      locationKind: Value(locationKind),
      locationValue: Value(locationValue),
      persistedGrant: Value(grant),
      sizeBytes: Value(item.sizeBytes),
      modifiedAt: Value(item.modifiedAt),
      lastOpenedAt: Value(item.lastOpenedAt),
      isFavorite: Value(item.isFavorite),
      folderId: Value(item.folderId),
      deletedAt: const Value(null),
    );
  }

  FileItem _toFileItem(DocumentEntry row) {
    final location = switch (row.locationKind) {
      'external' => ExternalLocation(
        uri: Uri.parse(row.locationValue),
        persistedGrant: row.persistedGrant,
      ),
      'missing' => MissingLocation(row.locationValue),
      _ => SandboxLocation(row.locationValue),
    };
    return FileItem(
      id: row.id,
      name: row.name,
      type:
          row.type == 'unknown' &&
              DocumentFileType.fromFileName(row.name) == DocumentFileType.zip
          ? DocumentFileType.zip
          : DocumentFileType.values.firstWhere(
              (value) => value.name == row.type,
              orElse: () => DocumentFileType.unknown,
            ),
      location: location,
      sizeBytes: row.sizeBytes,
      modifiedAt: row.modifiedAt,
      lastOpenedAt: row.lastOpenedAt,
      isFavorite: row.isFavorite,
      folderId: row.folderId,
    );
  }
}

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'document_database.g.dart';

@TableIndex(name: 'document_entries_name_idx', columns: {#name})
@TableIndex(name: 'document_entries_type_idx', columns: {#type})
@TableIndex(name: 'document_entries_favorite_idx', columns: {#isFavorite})
@TableIndex(name: 'document_entries_folder_idx', columns: {#folderId})
@TableIndex(name: 'document_entries_deleted_idx', columns: {#deletedAt})
class DocumentEntries extends Table {
  TextColumn get id => text()();

  TextColumn get name => text()();

  TextColumn get type => text()();

  TextColumn get locationKind => text()();

  TextColumn get locationValue => text()();

  TextColumn get persistedGrant => text().nullable()();

  IntColumn get sizeBytes => integer()();

  DateTimeColumn get modifiedAt => dateTime()();

  DateTimeColumn get lastOpenedAt => dateTime().nullable()();

  BoolColumn get isFavorite => boolean().withDefault(const Constant(false))();

  TextColumn get folderId => text().nullable()();

  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(tables: [DocumentEntries])
class DocumentAppDatabase extends _$DocumentAppDatabase {
  DocumentAppDatabase(super.e);

  DocumentAppDatabase.defaults() : super(driftDatabase(name: 'document_app'));

  DocumentAppDatabase.memory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.addColumn(documentEntries, documentEntries.deletedAt);
        await customStatement(
          'CREATE INDEX document_entries_deleted_idx '
          'ON document_entries (deleted_at)',
        );
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}

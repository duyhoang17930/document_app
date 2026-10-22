import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:document_app/core/document_app_core.dart';

FileItem _item({
  String id = 'file-1',
  String name = 'Budget.xlsx',
  bool favorite = false,
}) {
  final modifiedAt = DateTime.utc(2026, 1, 1);
  return FileItem(
    id: id,
    name: name,
    type: DocumentFileType.xlsx,
    location: SandboxLocation('/app/documents/$name'),
    sizeBytes: 42,
    modifiedAt: modifiedAt,
    isFavorite: favorite,
  );
}

void main() {
  test(
    'supports CRUD, filtering, favorites, and durable deletion state',
    () async {
      final database = DocumentAppDatabase.memory();
      addTearDown(database.close);
      final repository = DriftFileRepository(database);

      await repository.save(_item());
      expect((await repository.findById('file-1'))?.name, 'Budget.xlsx');
      expect(
        (await repository.list(query: 'budget', favoritesOnly: false)).length,
        1,
      );

      await repository.save(_item(name: 'Renamed.xlsx', favorite: true));
      expect(
        (await repository.list(favoritesOnly: true)).single.name,
        'Renamed.xlsx',
      );

      await repository.delete('file-1');
      expect(await repository.findById('file-1'), isNull);
      expect(await repository.list(), isEmpty);
      expect(
        () => repository.delete('file-1'),
        throwsA(isA<NotFoundFailure>()),
      );
    },
  );

  test('persists metadata after closing and reopening SQLite', () async {
    final directory = await Directory.systemTemp.createTemp('document-app-db-');
    addTearDown(() => directory.delete(recursive: true));
    final file = File(
      '${directory.path}${Platform.pathSeparator}documents.sqlite',
    );

    final firstDatabase = DocumentAppDatabase(NativeDatabase(file));
    final firstRepository = DriftFileRepository(firstDatabase);
    await firstRepository.save(_item(name: 'Original.xlsx'));
    await firstRepository.save(_item(name: 'Renamed.xlsx', favorite: true));
    await firstDatabase.close();

    final secondDatabase = DocumentAppDatabase(NativeDatabase(file));
    final loaded = await DriftFileRepository(secondDatabase).findById('file-1');
    expect(loaded?.name, 'Renamed.xlsx');
    expect(loaded?.isFavorite, isTrue);
    expect(loaded?.location, isA<SandboxLocation>());

    await DriftFileRepository(secondDatabase).delete('file-1');
    await secondDatabase.close();
    final thirdDatabase = DocumentAppDatabase(NativeDatabase(file));
    addTearDown(thirdDatabase.close);
    expect(await DriftFileRepository(thirdDatabase).findById('file-1'), isNull);
  });

  test('persists duplicate imports as separate metadata rows', () async {
    final directory = await Directory.systemTemp.createTemp(
      'document-app-files-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final service = SandboxFileService(root: directory);
    final database = DocumentAppDatabase.memory();
    addTearDown(database.close);
    final repository = DriftFileRepository(database);

    final first = await service.importBytes(bytes: <int>[1], name: 'copy.pdf');
    final second = await service.importBytes(bytes: <int>[2], name: 'copy.pdf');
    await repository.save(first);
    await repository.save(second);

    expect(
      (await repository.list()).map((item) => item.name),
      containsAll(['copy.pdf', 'copy (1).pdf']),
    );
  });

  test('lists newly modified unopened files before older files', () async {
    final database = DocumentAppDatabase.memory();
    addTearDown(database.close);
    final repository = DriftFileRepository(database);
    final old = FileItem(
      id: 'old',
      name: 'old.pdf',
      type: DocumentFileType.pdf,
      location: const MissingLocation('old'),
      sizeBytes: 1,
      modifiedAt: DateTime(2026, 1, 1),
    );
    final imported = FileItem(
      id: 'imported',
      name: 'imported.pdf',
      type: DocumentFileType.pdf,
      location: const MissingLocation('imported'),
      sizeBytes: 1,
      modifiedAt: DateTime(2026, 1, 2),
    );
    await repository.save(old);
    await repository.save(imported);

    expect((await repository.list()).map((item) => item.id), [
      'imported',
      'old',
    ]);
  });

  test('upgrades schema version 1 by adding deletion state', () async {
    final directory = await Directory.systemTemp.createTemp(
      'document-app-migration-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File(
      '${directory.path}${Platform.pathSeparator}documents.sqlite',
    );
    final legacy = sqlite3.open(file.path);
    legacy.execute('''
      CREATE TABLE document_entries (
        id TEXT NOT NULL PRIMARY KEY,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        location_kind TEXT NOT NULL,
        location_value TEXT NOT NULL,
        persisted_grant TEXT,
        size_bytes INTEGER NOT NULL,
        modified_at INTEGER NOT NULL,
        last_opened_at INTEGER,
        is_favorite INTEGER NOT NULL DEFAULT 0,
        folder_id TEXT
      )
    ''');
    legacy.execute(
      "INSERT INTO document_entries (id, name, type, location_kind, "
      "location_value, size_bytes, modified_at) VALUES "
      "('legacy-1', 'Legacy.pdf', 'pdf', 'sandbox', '/legacy.pdf', 10, 1000)",
    );
    legacy.execute(
      'CREATE INDEX document_entries_name_idx ON document_entries (name)',
    );
    legacy.execute(
      'CREATE INDEX document_entries_type_idx ON document_entries (type)',
    );
    legacy.execute(
      'CREATE INDEX document_entries_favorite_idx '
      'ON document_entries (is_favorite)',
    );
    legacy.execute(
      'CREATE INDEX document_entries_folder_idx ON document_entries (folder_id)',
    );
    legacy.execute('PRAGMA user_version = 1');
    legacy.dispose();

    final migrated = DocumentAppDatabase(NativeDatabase(file));
    addTearDown(migrated.close);
    final loaded = await DriftFileRepository(migrated).findById('legacy-1');
    expect(loaded?.name, 'Legacy.pdf');
    await DriftFileRepository(migrated).delete('legacy-1');
    expect(await DriftFileRepository(migrated).findById('legacy-1'), isNull);
  });
}

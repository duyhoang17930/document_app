import 'dart:io';

import 'package:document_app/core/document_app_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('sandbox file service', () {
    late Directory root;
    late SandboxFileService service;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('document_app_core_');
      service = SandboxFileService(root: root);
    });

    tearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });

    test('sanitizes names and makes duplicate imports unique', () async {
      final first = await service.importBytes(
        bytes: <int>[1, 2, 3],
        name: '../invoice:2026.pdf',
      );
      final second = await service.importBytes(
        bytes: <int>[4],
        name: '../invoice:2026.pdf',
      );

      expect(first.name, 'invoice_2026.pdf');
      expect(second.name, 'invoice_2026 (1).pdf');
      expect(await service.read(first), <int>[1, 2, 3]);
    });

    test('deleting an already-missing binary is safe', () async {
      final item = await service.importBytes(bytes: <int>[1], name: 'gone.pdf');
      final location = item.location;
      expect(location, isA<SandboxLocation>());
      await File((location as SandboxLocation).path).delete();

      await expectLater(service.delete(item), completes);
    });

    test('rejects writes outside the app sandbox', () async {
      final outside = File(
        '${root.parent.path}${Platform.pathSeparator}outside.pdf',
      );
      final item = FileItem(
        id: outside.path,
        name: outside.uri.pathSegments.last,
        type: DocumentFileType.pdf,
        location: SandboxLocation(outside.path),
        sizeBytes: 0,
        modifiedAt: DateTime.now(),
      );

      expect(
        () => service.write(item, <int>[1]),
        throwsA(isA<PermissionFailure>()),
      );
    });

    test('concurrent imports never overwrite each other', () async {
      final items = await Future.wait([
        service.importBytes(bytes: [1], name: 'report.docx'),
        SandboxFileService(
          root: root,
        ).importBytes(bytes: [2], name: 'report.docx'),
      ]);
      expect(items.map((item) => item.name).toSet(), {
        'report.docx',
        'report (1).docx',
      });
      expect(await service.read(items[0]), [1]);
      expect(await service.read(items[1]), [2]);
    });

    test('imports reserve names with interrupted-save artifacts', () async {
      final backup = File('${root.path}/report.docx.bak');
      await backup.writeAsBytes([1]);
      final imported = await service.importBytes(
        bytes: [2],
        name: 'report.docx',
      );
      expect(imported.name, 'report (1).docx');
      expect(await backup.readAsBytes(), [1]);
      expect(await File('${root.path}/report.docx').exists(), isFalse);
    });

    test('rejected staged imports never publish a file', () async {
      await expectLater(
        service.importBytes(
          bytes: [1, 2, 3],
          name: 'invalid.docx',
          validate: (staged) {
            expect(staged, [1, 2, 3]);
            throw const FormatException('Rejected document');
          },
        ),
        throwsFormatException,
      );
      expect(await File('${root.path}/invalid.docx').exists(), isFalse);
      expect(await File('${root.path}/invalid.docx.tmp').exists(), isFalse);
    });
  });

  test(
    'atomic writer retains a committed target with a stale backup',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'document_app_atomic_',
      );
      addTearDown(() async {
        if (await directory.exists()) await directory.delete(recursive: true);
      });
      final target = File('${directory.path}${Platform.pathSeparator}file.txt');
      await target.writeAsString('safe');
      await File('${target.path}.bak').writeAsString('backup');

      expect(await const AtomicFileWriter().recover(target), isFalse);
      expect(await target.readAsString(), 'safe');
      expect(await File('${target.path}.bak').exists(), isFalse);
    },
  );

  test('repository filters favorites and searches names', () async {
    final database = DocumentAppDatabase.memory();
    addTearDown(database.close);
    final repository = DriftFileRepository(database);
    final now = DateTime.now();
    await repository.save(
      FileItem(
        id: '1',
        name: 'Budget.xlsx',
        type: DocumentFileType.xlsx,
        location: const MissingLocation('test'),
        sizeBytes: 10,
        modifiedAt: now,
        lastOpenedAt: now,
        isFavorite: true,
      ),
    );

    final result = await repository.list(query: 'budget', favoritesOnly: true);
    expect(result.map((item) => item.id), contains('1'));
  });

  test('journal and secure values are isolated by key/document', () async {
    final journal = InMemoryDraftJournal();
    await journal.append(
      DraftJournalEntry(
        id: 'entry-1',
        documentId: 'doc-1',
        description: 'insert text',
        createdAt: DateTime(2026),
      ),
    );
    await journal.append(
      DraftJournalEntry(
        id: 'entry-2',
        documentId: 'doc-2',
        description: 'insert text',
        createdAt: DateTime(2026),
      ),
    );
    expect((await journal.entriesFor('doc-1')).single.id, 'entry-1');

    final secureStore = InMemorySecureValueStore();
    await secureStore.write('oauth-token', 'secret');
    expect(await secureStore.read('oauth-token'), 'secret');
    await secureStore.delete('oauth-token');
    expect(await secureStore.read('oauth-token'), isNull);
  });
}

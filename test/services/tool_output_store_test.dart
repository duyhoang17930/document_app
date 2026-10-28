import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/services/tool_output_store.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'saved output resolves edited bytes and current renamed sandbox path',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'document-app-tool-output-',
      );
      final database = DocumentAppDatabase.memory();
      addTearDown(() async {
        await database.close();
        if (await root.exists()) await root.delete(recursive: true);
      });
      final repository = DriftFileRepository(database);
      final files = SandboxFileService(root: root);
      final store = LocalToolOutputStore(
        fileService: files,
        repository: repository,
        persistMetadata: () async {},
      );
      final firstBytes = Uint8List.fromList([37, 80, 68, 70, 1, 2, 3]);
      final editedBytes = Uint8List.fromList([4, 5, 6, 7]);
      final saved = (await store.save([
        ToolOutputPart(
          name: 'output.pdf',
          type: DocumentFileType.pdf,
          bytes: firstBytes,
        ),
      ])).single;

      await files.write(saved, editedBytes);
      final edited = await store.resolveSaved(saved);
      expect(edited.item.id, saved.id);
      expect(edited.bytes, editedBytes);

      final renamed = await files.rename(
        edited.item,
        'renamed-output.pdf',
        commit: repository.save,
      );
      final latest = await store.resolveSaved(saved);
      expect(latest.item.name, renamed.name);
      expect(
        (latest.item.location as SandboxLocation).path,
        (renamed.location as SandboxLocation).path,
      );
      expect(latest.bytes, editedBytes);

      await files.delete(renamed);
      await repository.delete(renamed.id);
      await expectLater(
        store.resolveSaved(saved),
        throwsA(isA<NotFoundFailure>()),
      );
    },
  );

  test(
    'FA-07 rolls back a commit-then-throw batch and retry is idempotent',
    () async {
      final root = await Directory.systemTemp.createTemp('tool-output-retry-');
      final database = DocumentAppDatabase.memory();
      addTearDown(() async {
        await database.close();
        if (await root.exists()) await root.delete(recursive: true);
      });
      final repository = _FailOnceBatchRepository(
        DriftFileRepository(database),
      );
      final files = SandboxFileService(root: root);
      final store = LocalToolOutputStore(
        fileService: files,
        repository: repository,
        persistMetadata: () async {},
      );
      final firstBytes = Uint8List.fromList([37, 80, 68, 70, 1, 2]);
      final secondBytes = Uint8List.fromList([37, 80, 68, 70, 3, 4]);
      final parts = [
        ToolOutputPart(
          name: 'first.pdf',
          type: DocumentFileType.pdf,
          bytes: firstBytes,
        ),
        ToolOutputPart(
          name: 'second.pdf',
          type: DocumentFileType.pdf,
          bytes: secondBytes,
        ),
      ];

      await expectLater(store.save(parts), throwsA(isA<StateError>()));
      expect(await repository.list(), isEmpty);
      expect(await database.select(database.documentEntries).get(), isEmpty);
      expect(await _outputFiles(root), isEmpty);
      expect(await _transactionArtifacts(root), isEmpty);

      final saved = await store.save(parts);
      expect(saved, hasLength(2));
      final repeated = await store.save(parts);
      expect(repeated.map((item) => item.id), saved.map((item) => item.id));
      expect(await repository.list(), hasLength(2));
      expect(
        await database.select(database.documentEntries).get(),
        hasLength(2),
      );
      expect(await _outputFiles(root), hasLength(2));
      expect(await files.read(saved[0]), firstBytes);
      expect(await files.read(saved[1]), secondBytes);
      expect(firstBytes, [37, 80, 68, 70, 1, 2]);
      expect(secondBytes, [37, 80, 68, 70, 3, 4]);
    },
  );

  test(
    'failure at first, middle, or final repository save leaves no batch',
    () async {
      for (final failureIndex in [1, 2, 3]) {
        final root = await Directory.systemTemp.createTemp(
          'tool-output-failure-$failureIndex-',
        );
        final database = DocumentAppDatabase.memory();
        try {
          final repository = _FailOnceRepository(
            DriftFileRepository(database),
            failOnSave: failureIndex,
            commitBeforeThrow: true,
          );
          final files = SandboxFileService(root: root);
          final parts = [
            for (var index = 0; index < 3; index++)
              ToolOutputPart(
                name: 'part-$index.pdf',
                type: DocumentFileType.pdf,
                bytes: Uint8List.fromList([37, 80, 68, 70, index]),
              ),
          ];
          final store = LocalToolOutputStore(
            fileService: files,
            repository: repository,
            persistMetadata: () async {},
          );

          await expectLater(store.save(parts), throwsA(isA<StateError>()));
          expect(
            await repository.list(),
            isEmpty,
            reason: 'failure $failureIndex',
          );
          expect(
            await _outputFiles(root),
            isEmpty,
            reason: 'failure $failureIndex',
          );
          expect(await _transactionArtifacts(root), isEmpty);
        } finally {
          await database.close();
          if (await root.exists()) await root.delete(recursive: true);
        }
      }
    },
  );

  test(
    'filesystem, validation, and cancellation failures roll back owned files',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'tool-output-input-fail-',
      );
      final database = DocumentAppDatabase.memory();
      addTearDown(() async {
        await database.close();
        if (await root.exists()) await root.delete(recursive: true);
      });
      final repository = DriftFileRepository(database);
      final files = _FailOnceFileService(
        SandboxFileService(root: root),
        failOnImport: 2,
      );
      final store = LocalToolOutputStore(
        fileService: files,
        repository: repository,
        persistMetadata: () async {},
      );
      final parts = [
        ToolOutputPart(
          name: 'first.pdf',
          type: DocumentFileType.pdf,
          bytes: Uint8List.fromList([37, 80, 68, 70, 1]),
        ),
        ToolOutputPart(
          name: 'second.pdf',
          type: DocumentFileType.pdf,
          bytes: Uint8List.fromList([37, 80, 68, 70, 2]),
        ),
      ];

      await expectLater(store.save(parts), throwsA(isA<FileSystemException>()));
      expect(await repository.list(), isEmpty);
      expect(await _outputFiles(root), isEmpty);

      final invalidParts = [
        parts.first,
        ToolOutputPart(
          name: 'corrupt.pdf',
          type: DocumentFileType.pdf,
          bytes: Uint8List.fromList([1, 2, 3]),
        ),
      ];
      await expectLater(
        store.save(invalidParts),
        throwsA(isA<CorruptFileFailure>()),
      );
      expect(await repository.list(), isEmpty);
      expect(await _outputFiles(root), isEmpty);

      final corruptingStore = LocalToolOutputStore(
        fileService: _CorruptingFileService(SandboxFileService(root: root)),
        repository: repository,
        persistMetadata: () async {},
      );
      await expectLater(
        corruptingStore.save([
          ToolOutputPart(
            name: 'changed-during-import.pdf',
            type: DocumentFileType.pdf,
            bytes: Uint8List.fromList([37, 80, 68, 70, 7]),
          ),
        ]),
        throwsA(isA<CorruptFileFailure>()),
      );
      expect(await repository.list(), isEmpty);
      expect(await _outputFiles(root), isEmpty);
      expect(await _transactionArtifacts(root), isEmpty);

      await expectLater(
        store.save(parts, isCancelled: () => true),
        throwsA(isA<ToolOutputSaveCancelled>()),
      );
      expect(await repository.list(), isEmpty);
      expect(await _outputFiles(root), isEmpty);

      var cancellationChecks = 0;
      await expectLater(
        store.save(parts, isCancelled: () => ++cancellationChecks == 2),
        throwsA(isA<ToolOutputSaveCancelled>()),
      );
      expect(await repository.list(), isEmpty);
      expect(await _outputFiles(root), isEmpty);
      expect(await _transactionArtifacts(root), isEmpty);
    },
  );

  test('rollback retries a transient file deletion failure once', () async {
    final root = await Directory.systemTemp.createTemp(
      'tool-output-delete-retry-',
    );
    final database = DocumentAppDatabase.memory();
    addTearDown(() async {
      await database.close();
      if (await root.exists()) await root.delete(recursive: true);
    });
    final files = _FailOnceDeleteFileService(SandboxFileService(root: root));
    final repository = _FailOnceRepository(
      DriftFileRepository(database),
      failOnSave: 1,
      commitBeforeThrow: true,
    );
    final store = LocalToolOutputStore(
      fileService: files,
      repository: repository,
      persistMetadata: () async {},
    );

    await expectLater(
      store.save([
        ToolOutputPart(
          name: 'rollback.pdf',
          type: DocumentFileType.pdf,
          bytes: Uint8List.fromList([37, 80, 68, 70, 1]),
        ),
      ]),
      throwsA(isA<StateError>()),
    );
    expect(files.deleteCalls, 2);
    expect(await repository.list(), isEmpty);
    expect(await _outputFiles(root), isEmpty);
  });

  test(
    'concurrent saves of one batch share a single persistence operation',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'tool-output-concurrent-',
      );
      final database = DocumentAppDatabase.memory();
      addTearDown(() async {
        await database.close();
        if (await root.exists()) await root.delete(recursive: true);
      });
      final repository = _PausingRepository(DriftFileRepository(database));
      final files = SandboxFileService(root: root);
      final store = LocalToolOutputStore(
        fileService: files,
        repository: repository,
        persistMetadata: () async {},
      );
      final parts = [
        ToolOutputPart(
          name: 'first.pdf',
          type: DocumentFileType.pdf,
          bytes: Uint8List.fromList([37, 80, 68, 70, 1]),
        ),
        ToolOutputPart(
          name: 'second.pdf',
          type: DocumentFileType.pdf,
          bytes: Uint8List.fromList([37, 80, 68, 70, 2]),
        ),
      ];

      final first = store.save(parts);
      await repository.firstSaveStarted.future;
      final second = store.save(parts);
      repository.releaseFirstSave.complete();
      final results = await Future.wait([first, second]);

      expect(
        results[0].map((item) => item.id),
        results[1].map((item) => item.id),
      );
      expect(await repository.list(), hasLength(2));
      expect(await _outputFiles(root), hasLength(2));
      expect(
        await database.select(database.documentEntries).get(),
        hasLength(2),
      );
    },
  );

  test(
    'independent output batches can save concurrently without cross-rollback',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'tool-output-independent-',
      );
      final database = DocumentAppDatabase.memory();
      addTearDown(() async {
        await database.close();
        if (await root.exists()) await root.delete(recursive: true);
      });
      final files = SandboxFileService(root: root);
      final repository = DriftFileRepository(database);
      final store = LocalToolOutputStore(
        fileService: files,
        repository: repository,
        persistMetadata: () async {},
      );
      final first = [
        ToolOutputPart(
          name: 'first.pdf',
          type: DocumentFileType.pdf,
          bytes: Uint8List.fromList([37, 80, 68, 70, 1]),
        ),
      ];
      final second = [
        ToolOutputPart(
          name: 'second.pdf',
          type: DocumentFileType.pdf,
          bytes: Uint8List.fromList([37, 80, 68, 70, 2]),
        ),
      ];

      final results = await Future.wait([
        store.save(first),
        store.save(second),
      ]);

      expect(results.expand((batch) => batch), hasLength(2));
      expect(await repository.list(), hasLength(2));
      expect(await _outputFiles(root), hasLength(2));
    },
  );

  test(
    'duplicate output names are uniquely stored and metadata failure rolls back',
    () async {
      final root = await Directory.systemTemp.createTemp('tool-output-names-');
      final database = DocumentAppDatabase.memory();
      addTearDown(() async {
        await database.close();
        if (await root.exists()) await root.delete(recursive: true);
      });
      final repository = DriftFileRepository(database);
      final files = SandboxFileService(root: root);
      final duplicateNameParts = [
        ToolOutputPart(
          name: 'report.pdf',
          type: DocumentFileType.pdf,
          bytes: Uint8List.fromList([37, 80, 68, 70, 1]),
        ),
        ToolOutputPart(
          name: 'report.pdf',
          type: DocumentFileType.pdf,
          bytes: Uint8List.fromList([37, 80, 68, 70, 2]),
        ),
      ];
      final saved = await LocalToolOutputStore(
        fileService: files,
        repository: repository,
        persistMetadata: () async {},
      ).save(duplicateNameParts);
      expect(saved.map((item) => item.name), ['report.pdf', 'report (1).pdf']);
      expect(saved.map((item) => item.id).toSet(), hasLength(2));
      expect(await _outputFiles(root), hasLength(2));

      await expectLater(
        LocalToolOutputStore(
          fileService: files,
          repository: repository,
          persistMetadata: () async =>
              throw StateError('metadata write failed'),
        ).save([
          ToolOutputPart(
            name: 'metadata.pdf',
            type: DocumentFileType.pdf,
            bytes: Uint8List.fromList([37, 80, 68, 70, 1]),
          ),
        ]),
        throwsA(isA<StateError>()),
      );
      expect(await repository.list(), hasLength(2));
      expect(await _outputFiles(root), hasLength(2));
    },
  );

  test('local library batch commit notifies observers once', () async {
    final root = await Directory.systemTemp.createTemp('tool-output-notify-');
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
    final library = LocalDocumentLibrary(root: root);
    addTearDown(library.database.close);
    final files = await library.initializeForDisplay();
    expect(files, isNotNull);
    var notifications = 0;
    library.addListener(() => notifications++);
    final store = LocalToolOutputStore(
      fileService: files,
      repository: library.repository,
      persistMetadata: library.persistMetadata,
    );
    final saved = await store.save([
      ToolOutputPart(
        name: 'one.pdf',
        type: DocumentFileType.pdf,
        bytes: Uint8List.fromList([37, 80, 68, 70, 1]),
      ),
      ToolOutputPart(
        name: 'two.pdf',
        type: DocumentFileType.pdf,
        bytes: Uint8List.fromList([37, 80, 68, 70, 2]),
      ),
    ]);
    expect(saved, hasLength(2));
    expect(notifications, 1);
    expect(await library.repository.list(), hasLength(2));
  });

  test(
    'samples local output save latency and retained payload bytes',
    () async {
      final root = await Directory.systemTemp.createTemp('tool-output-perf-');
      final database = DocumentAppDatabase.memory();
      addTearDown(() async {
        await database.close();
        if (await root.exists()) await root.delete(recursive: true);
      });
      final files = SandboxFileService(root: root);
      final repository = DriftFileRepository(database);
      final store = LocalToolOutputStore(
        fileService: files,
        repository: repository,
        persistMetadata: () async {},
      );
      final timings = <int, List<int>>{1: <int>[], 2: <int>[], 10: <int>[]};
      var savedItems = 0;
      var payloadBytes = 0;
      var warmCacheHitUs = -1;
      for (final count in timings.keys) {
        for (var sample = 0; sample < 5; sample++) {
          final bytes = Uint8List(4096)..setRange(0, 4, [37, 80, 68, 70]);
          final parts = [
            for (var index = 0; index < count; index++)
              ToolOutputPart(
                name: 'bench-$count-$sample-$index.pdf',
                type: DocumentFileType.pdf,
                bytes: bytes,
              ),
          ];
          final stopwatch = Stopwatch()..start();
          final saved = await store.save(parts);
          stopwatch.stop();
          timings[count]!.add(stopwatch.elapsedMicroseconds);
          savedItems += saved.length;
          payloadBytes += saved.fold<int>(
            0,
            (sum, item) => sum + item.sizeBytes,
          );
          if (count == 1 && sample == 4) {
            stopwatch
              ..reset()
              ..start();
            await store.save(parts);
            stopwatch.stop();
            warmCacheHitUs = stopwatch.elapsedMicroseconds;
          }
        }
      }
      final medians = {
        for (final entry in timings.entries)
          entry.key: (entry.value..sort())[entry.value.length ~/ 2],
      };
      expect(await repository.list(), hasLength(savedItems));
      expect(await _outputFiles(root), hasLength(savedItems));
      expect(await _transactionArtifacts(root), isEmpty);
      // ignore: avoid_print
      print(
        '[ToolOutputSavePerf][host] samples=5 '
        'medianUs(single=${medians[1]},batch2=${medians[2]},'
        'batch10=${medians[10]},sameDraft=$warmCacheHitUs) '
        'files=$savedItems payloadBytes=$payloadBytes',
      );
    },
  );

  test(
    'Drift batch registration rolls back all rows on a later ID conflict',
    () async {
      final database = DocumentAppDatabase.memory();
      addTearDown(database.close);
      final repository = DriftFileRepository(database);
      final first = FileItem(
        id: 'same-generated-id',
        name: 'first.pdf',
        type: DocumentFileType.pdf,
        location: const MissingLocation('first'),
        sizeBytes: 1,
        modifiedAt: DateTime(2026),
      );

      await expectLater(
        repository.saveBatch([first, first.copyWith(name: 'second.pdf')]),
        throwsA(anything),
      );
      expect(await repository.findById(first.id), isNull);
    },
  );
}

Future<List<String>> _outputFiles(Directory root) async =>
    (await root.list(followLinks: false).toList())
        .whereType<File>()
        .map((file) => file.uri.pathSegments.last)
        .where((name) => name != documentAppStorageLockName)
        .toList()
      ..sort();

Future<List<String>> _transactionArtifacts(Directory root) async =>
    (await root.list(followLinks: false).toList())
        .whereType<File>()
        .map((file) => file.uri.pathSegments.last)
        .where((name) => name.endsWith('.tmp') || name.endsWith('.bak'))
        .toList()
      ..sort();

final class _FailOnceRepository implements FileRepository {
  _FailOnceRepository(
    this.delegate, {
    required this.failOnSave,
    required this.commitBeforeThrow,
  });

  final FileRepository delegate;
  final int failOnSave;
  final bool commitBeforeThrow;
  int _saveCount = 0;
  bool _failed = false;

  @override
  Future<List<FileItem>> list({
    String? query,
    DocumentFileType? type,
    String? folderId,
    bool favoritesOnly = false,
  }) => delegate.list(
    query: query,
    type: type,
    folderId: folderId,
    favoritesOnly: favoritesOnly,
  );

  @override
  Future<FileItem?> findById(String id) => delegate.findById(id);

  @override
  Future<void> save(FileItem item) async {
    _saveCount++;
    final shouldFail = !_failed && _saveCount == failOnSave;
    if (shouldFail && !commitBeforeThrow) {
      _failed = true;
      throw StateError('injected repository save failure');
    }
    await delegate.save(item);
    if (shouldFail) {
      _failed = true;
      throw StateError('injected repository post-commit failure');
    }
  }

  @override
  Future<void> delete(String id) => delegate.delete(id);
}

final class _FailOnceBatchRepository implements BatchFileRepository {
  _FailOnceBatchRepository(this.delegate);

  final BatchFileRepository delegate;
  bool _failed = false;

  @override
  Future<List<FileItem>> list({
    String? query,
    DocumentFileType? type,
    String? folderId,
    bool favoritesOnly = false,
  }) => delegate.list(
    query: query,
    type: type,
    folderId: folderId,
    favoritesOnly: favoritesOnly,
  );

  @override
  Future<FileItem?> findById(String id) => delegate.findById(id);

  @override
  Future<void> save(FileItem item) => delegate.save(item);

  @override
  Future<void> saveBatch(List<FileItem> items) async {
    await delegate.saveBatch(items);
    if (!_failed) {
      _failed = true;
      throw StateError('injected post-commit batch failure');
    }
  }

  @override
  Future<void> discardBatch(List<String> ids) => delegate.discardBatch(ids);

  @override
  Future<void> delete(String id) => delegate.delete(id);
}

final class _FailOnceFileService implements FileService {
  _FailOnceFileService(this.delegate, {required this.failOnImport});

  final FileService delegate;
  final int failOnImport;
  int _importCount = 0;

  @override
  Future<FileItem> importBytes({
    required List<int> bytes,
    required String name,
    FileBytesValidator? validate,
  }) async {
    _importCount++;
    if (_importCount == failOnImport) {
      throw const FileSystemException('Injected import failure.');
    }
    return delegate.importBytes(bytes: bytes, name: name, validate: validate);
  }

  @override
  Future<List<int>> read(FileItem item) => delegate.read(item);

  @override
  Future<void> write(FileItem item, List<int> bytes) =>
      delegate.write(item, bytes);

  @override
  Future<void> delete(FileItem item) => delegate.delete(item);
}

final class _CorruptingFileService implements FileService {
  _CorruptingFileService(this.delegate);

  final FileService delegate;

  @override
  Future<FileItem> importBytes({
    required List<int> bytes,
    required String name,
    FileBytesValidator? validate,
  }) => delegate.importBytes(bytes: [1, 2, 3], name: name, validate: validate);

  @override
  Future<List<int>> read(FileItem item) => delegate.read(item);

  @override
  Future<void> write(FileItem item, List<int> bytes) =>
      delegate.write(item, bytes);

  @override
  Future<void> delete(FileItem item) => delegate.delete(item);
}

final class _FailOnceDeleteFileService implements FileService {
  _FailOnceDeleteFileService(this.delegate);

  final FileService delegate;
  int deleteCalls = 0;

  @override
  Future<FileItem> importBytes({
    required List<int> bytes,
    required String name,
    FileBytesValidator? validate,
  }) => delegate.importBytes(bytes: bytes, name: name, validate: validate);

  @override
  Future<List<int>> read(FileItem item) => delegate.read(item);

  @override
  Future<void> write(FileItem item, List<int> bytes) =>
      delegate.write(item, bytes);

  @override
  Future<void> delete(FileItem item) async {
    deleteCalls++;
    if (deleteCalls == 1) {
      throw const FileSystemException('Transient injected delete failure.');
    }
    await delegate.delete(item);
  }
}

final class _PausingRepository implements FileRepository {
  _PausingRepository(this.delegate);

  final FileRepository delegate;
  final firstSaveStarted = Completer<void>();
  final releaseFirstSave = Completer<void>();
  bool _paused = false;

  @override
  Future<List<FileItem>> list({
    String? query,
    DocumentFileType? type,
    String? folderId,
    bool favoritesOnly = false,
  }) => delegate.list(
    query: query,
    type: type,
    folderId: folderId,
    favoritesOnly: favoritesOnly,
  );

  @override
  Future<FileItem?> findById(String id) => delegate.findById(id);

  @override
  Future<void> save(FileItem item) async {
    if (!_paused) {
      _paused = true;
      firstSaveStarted.complete();
      await releaseFirstSave.future;
    }
    await delegate.save(item);
  }

  @override
  Future<void> delete(String id) => delegate.delete(id);
}

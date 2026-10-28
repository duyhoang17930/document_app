import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/services/tool_output_store.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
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
    'same draft saves independently to sequentially used storage targets',
    () async {
      final containerA = await Directory.systemTemp.createTemp(
        'tool-output-target-a-',
      );
      final containerB = await Directory.systemTemp.createTemp(
        'tool-output-target-b-',
      );
      final rootA = Directory(
        '${containerA.path}${Platform.pathSeparator}sandbox',
      );
      final rootB = Directory(
        '${containerB.path}${Platform.pathSeparator}sandbox',
      );
      await Future.wait([rootA.create(), rootB.create()]);
      final previousDriftWarning =
          driftRuntimeOptions.dontWarnAboutMultipleDatabases;
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final databaseA = DocumentAppDatabase(
        NativeDatabase(
          File('${containerA.path}${Platform.pathSeparator}library.sqlite'),
        ),
      );
      final databaseB = DocumentAppDatabase(
        NativeDatabase(
          File('${containerB.path}${Platform.pathSeparator}library.sqlite'),
        ),
      );
      addTearDown(() async {
        await databaseA.close();
        await databaseB.close();
        driftRuntimeOptions.dontWarnAboutMultipleDatabases =
            previousDriftWarning;
        if (await containerA.exists()) await containerA.delete(recursive: true);
        if (await containerB.exists()) await containerB.delete(recursive: true);
      });

      final filesA = SandboxFileService(root: rootA);
      final filesB = SandboxFileService(root: rootB);
      final repositoryA = DriftFileRepository(databaseA);
      final repositoryB = DriftFileRepository(databaseB);
      final storeA = LocalToolOutputStore(
        fileService: filesA,
        repository: repositoryA,
        persistMetadata: () async {},
      );
      final storeB = LocalToolOutputStore(
        fileService: filesB,
        repository: repositoryB,
        persistMetadata: () async {},
      );
      final sourceBytes = Uint8List.fromList([37, 80, 68, 70, 11, 12, 13]);
      final parts = [
        ToolOutputPart(
          name: 'shared.pdf',
          type: DocumentFileType.pdf,
          bytes: sourceBytes,
        ),
        ToolOutputPart(
          name: 'shared-copy.pdf',
          type: DocumentFileType.pdf,
          bytes: Uint8List.fromList([37, 80, 68, 70, 21, 22, 23]),
        ),
      ];

      final savedA = await storeA.save(parts);
      final savedB = await storeB.save(parts);
      final rowsA = await repositoryA.list();
      final rowsB = await repositoryB.list();
      final binariesA = await _binaryHashes(rootA);
      final binariesB = await _binaryHashes(rootB);
      final evidence = {
        'draftPartsIdentity': identityHashCode(parts),
        'storeAIdentity': identityHashCode(storeA),
        'storeBIdentity': identityHashCode(storeB),
        'targetA': await rootA.resolveSymbolicLinks(),
        'targetB': await rootB.resolveSymbolicLinks(),
        'repositoryAIdentity': identityHashCode(repositoryA),
        'repositoryBIdentity': identityHashCode(repositoryB),
        'returnedA': savedA
            .map(
              (item) => {
                'id': item.id,
                'path': (item.location as SandboxLocation).path,
              },
            )
            .toList(),
        'returnedB': savedB
            .map(
              (item) => {
                'id': item.id,
                'path': (item.location as SandboxLocation).path,
              },
            )
            .toList(),
        'rowCounts': {'A': rowsA.length, 'B': rowsB.length},
        'binaryCounts': {'A': binariesA.length, 'B': binariesB.length},
        'binaryHashes': {'A': binariesA, 'B': binariesB},
      };
      // ignore: avoid_print
      print('RA03_CROSS_TARGET_EVIDENCE ${jsonEncode(evidence)}');

      expect(rowsA, hasLength(2));
      expect(rowsB, hasLength(2));
      expect(savedA, hasLength(2));
      expect(savedB, hasLength(2));
      expect(
        savedA
            .map((item) => item.id)
            .toSet()
            .intersection(savedB.map((item) => item.id).toSet()),
        isEmpty,
      );
      for (var index = 0; index < parts.length; index++) {
        final pathA = (savedA[index].location as SandboxLocation).path;
        final pathB = (savedB[index].location as SandboxLocation).path;
        expect(pathA, isNot(pathB));
        expect(pathA, startsWith(rootA.path));
        expect(pathB, startsWith(rootB.path));
        expect(await filesA.read(savedA[index]), parts[index].bytes);
        expect(await filesB.read(savedB[index]), parts[index].bytes);
      }
      expect(await _binaryHashes(rootA), hasLength(2));
      expect(await _binaryHashes(rootB), hasLength(2));
      expect(sourceBytes, [37, 80, 68, 70, 11, 12, 13]);

      // A distinct list identity is a distinct logical save. Reverse the
      // target order to verify that B-first cannot seed A's cached result.
      final sameContentNewIdentity = List<ToolOutputPart>.of(parts);
      final savedBFirst = await storeB.save(sameContentNewIdentity);
      final savedASecond = await storeA.save(sameContentNewIdentity);
      expect(
        savedBFirst
            .map((item) => item.id)
            .toSet()
            .intersection(savedASecond.map((item) => item.id).toSet()),
        isEmpty,
      );
      expect(await repositoryA.list(), hasLength(4));
      expect(await repositoryB.list(), hasLength(4));
      expect(await _binaryHashes(rootA), hasLength(4));
      expect(await _binaryHashes(rootB), hasLength(4));
      expect(await filesA.read(savedASecond.first), parts.first.bytes);
      expect(await filesB.read(savedBFirst.first), parts.first.bytes);
    },
  );

  test(
    'concurrent target failures roll back and retry only their own batch',
    () async {
      await _crossTargetFailureScenario(failA: true);
      await _crossTargetFailureScenario(failA: false);
    },
  );

  test('idempotency scope is one store instance for a shared target', () async {
    final root = await Directory.systemTemp.createTemp(
      'tool-output-shared-target-',
    );
    final database = DocumentAppDatabase.memory();
    addTearDown(() async {
      await database.close();
      if (await root.exists()) await root.delete(recursive: true);
    });
    final files = SandboxFileService(root: root);
    final repository = DriftFileRepository(database);
    var metadataWrites = 0;
    final storeA = LocalToolOutputStore(
      fileService: files,
      repository: repository,
      persistMetadata: () async => metadataWrites++,
    );
    final storeB = LocalToolOutputStore(
      fileService: files,
      repository: repository,
      persistMetadata: () async => metadataWrites++,
    );
    final parts = [
      ToolOutputPart(
        name: 'shared-target.pdf',
        type: DocumentFileType.pdf,
        bytes: Uint8List.fromList([37, 80, 68, 70, 51]),
      ),
    ];

    final savedA = await storeA.save(parts);
    final repeatedA = await storeA.save(parts);
    final savedB = await storeB.save(parts);
    final repeatedB = await storeB.save(parts);

    expect(savedA.single.id, repeatedA.single.id);
    expect(savedB.single.id, repeatedB.single.id);
    expect(savedA.single.id, isNot(savedB.single.id));
    expect(savedA.single.name, 'shared-target.pdf');
    expect(savedB.single.name, 'shared-target (1).pdf');
    expect(await repository.list(), hasLength(2));
    expect(await _outputFiles(root), hasLength(2));
    expect(metadataWrites, 2);
    expect(await files.read(savedA.single), [37, 80, 68, 70, 51]);
    expect(await files.read(savedB.single), [37, 80, 68, 70, 51]);
  });

  test(
    'a saved parts identity replays its original bytes; revisions need a new list',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'tool-output-content-revision-',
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
      final mutableSource = Uint8List.fromList([37, 80, 68, 70, 11, 12]);
      final draft = ToolOutputDraft(
        primary: ToolOutputPart(
          name: 'revision.pdf',
          type: DocumentFileType.pdf,
          bytes: mutableSource,
        ),
      );
      final savedBytes = List<int>.of(mutableSource);
      final first = await store.save(draft.parts);
      expect(mutableSource, savedBytes);

      mutableSource[5] = 99;
      final replay = await store.save(draft.parts);
      expect(replay.single.id, first.single.id);
      expect(await files.read(replay.single), savedBytes);
      expect(await _outputFiles(root), hasLength(1));

      final revisedDraft = ToolOutputDraft(
        primary: ToolOutputPart(
          name: 'revision.pdf',
          type: DocumentFileType.pdf,
          bytes: Uint8List.fromList(mutableSource),
        ),
      );
      final revised = await store.save(revisedDraft.parts);
      expect(revised.single.id, isNot(first.single.id));
      expect(await files.read(revised.single), mutableSource);
      expect(await _outputFiles(root), hasLength(2));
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

Future<void> _crossTargetFailureScenario({required bool failA}) async {
  final containerA = await Directory.systemTemp.createTemp(
    'tool-output-failure-target-a-',
  );
  final containerB = await Directory.systemTemp.createTemp(
    'tool-output-failure-target-b-',
  );
  final rootA = Directory('${containerA.path}${Platform.pathSeparator}sandbox');
  final rootB = Directory('${containerB.path}${Platform.pathSeparator}sandbox');
  await Future.wait([rootA.create(), rootB.create()]);
  final previousDriftWarning =
      driftRuntimeOptions.dontWarnAboutMultipleDatabases;
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final databaseA = DocumentAppDatabase(
    NativeDatabase(
      File('${containerA.path}${Platform.pathSeparator}library.sqlite'),
    ),
  );
  final databaseB = DocumentAppDatabase(
    NativeDatabase(
      File('${containerB.path}${Platform.pathSeparator}library.sqlite'),
    ),
  );
  try {
    final delegateA = DriftFileRepository(databaseA);
    final delegateB = DriftFileRepository(databaseB);
    final FileRepository repositoryA = failA
        ? _FailOnceBatchRepository(delegateA)
        : delegateA;
    final FileRepository repositoryB = failA
        ? delegateB
        : _FailOnceBatchRepository(delegateB);
    final filesA = SandboxFileService(root: rootA);
    final filesB = SandboxFileService(root: rootB);
    var metadataWritesA = 0;
    var metadataWritesB = 0;
    final storeA = LocalToolOutputStore(
      fileService: filesA,
      repository: repositoryA,
      persistMetadata: () async => metadataWritesA++,
    );
    final storeB = LocalToolOutputStore(
      fileService: filesB,
      repository: repositoryB,
      persistMetadata: () async => metadataWritesB++,
    );
    final sourceBytes = <Uint8List>[
      Uint8List.fromList([37, 80, 68, 70, 31, 32]),
      Uint8List.fromList([37, 80, 68, 70, 41, 42]),
    ];
    final parts = [
      for (var index = 0; index < sourceBytes.length; index++)
        ToolOutputPart(
          name: 'parallel-$index.pdf',
          type: DocumentFileType.pdf,
          bytes: sourceBytes[index],
        ),
    ];

    Future<Object> capture(Future<List<FileItem>> future) => future
        .then<Object>((items) => items)
        .catchError((Object error) => error);

    final outcomes = await Future.wait<Object>([
      capture(storeA.save(parts)),
      capture(storeB.save(parts)),
    ]);
    final outcomeA = outcomes[0];
    final outcomeB = outcomes[1];
    final successOutcome = failA ? outcomeB : outcomeA;
    final failedOutcome = failA ? outcomeA : outcomeB;
    final successItems = successOutcome as List<FileItem>;
    expect(failedOutcome, isA<StateError>());

    final failedRepository = failA ? repositoryA : repositoryB;
    final successfulRepository = failA ? repositoryB : repositoryA;
    final failedRoot = failA ? rootA : rootB;
    final successfulRoot = failA ? rootB : rootA;
    final failedDatabase = failA ? databaseA : databaseB;
    final successfulDatabase = failA ? databaseB : databaseA;
    expect(await failedRepository.list(), isEmpty);
    expect(
      await failedDatabase.select(failedDatabase.documentEntries).get(),
      isEmpty,
    );
    expect(await _outputFiles(failedRoot), isEmpty);
    expect(await _transactionArtifacts(failedRoot), isEmpty);
    expect(failA ? metadataWritesA : metadataWritesB, 0);
    expect(await successfulRepository.list(), hasLength(2));
    expect(
      await successfulDatabase.select(successfulDatabase.documentEntries).get(),
      hasLength(2),
    );
    expect(await _outputFiles(successfulRoot), hasLength(2));
    expect(failA ? metadataWritesB : metadataWritesA, 1);

    final failedStore = failA ? storeA : storeB;
    final successfulStore = failA ? storeB : storeA;
    final retryItems = await failedStore.save(parts);
    final repeatedSuccessfulItems = await successfulStore.save(parts);
    expect(retryItems, hasLength(2));
    expect(
      retryItems
          .map((item) => item.id)
          .toSet()
          .intersection(successItems.map((item) => item.id).toSet()),
      isEmpty,
    );
    expect(
      retryItems.map((item) => item.id).toSet(),
      (await failedRepository.list()).map((item) => item.id).toSet(),
    );
    expect(
      repeatedSuccessfulItems.map((item) => item.id),
      successItems.map((item) => item.id),
    );
    expect(await failedRepository.list(), hasLength(2));
    expect(await _outputFiles(failedRoot), hasLength(2));
    expect(failA ? metadataWritesA : metadataWritesB, 1);
    expect(failA ? metadataWritesB : metadataWritesA, 1);

    for (var index = 0; index < parts.length; index++) {
      final itemA = (failA ? retryItems : successItems)[index];
      final itemB = (failA ? successItems : retryItems)[index];
      expect((itemA.location as SandboxLocation).path, startsWith(rootA.path));
      expect((itemB.location as SandboxLocation).path, startsWith(rootB.path));
      expect(await filesA.read(itemA), sourceBytes[index]);
      expect(await filesB.read(itemB), sourceBytes[index]);
    }
    expect(sourceBytes[0], [37, 80, 68, 70, 31, 32]);
    expect(sourceBytes[1], [37, 80, 68, 70, 41, 42]);
  } finally {
    await databaseA.close();
    await databaseB.close();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = previousDriftWarning;
    if (await containerA.exists()) await containerA.delete(recursive: true);
    if (await containerB.exists()) await containerB.delete(recursive: true);
  }
}

Future<List<Map<String, Object>>> _binaryHashes(Directory root) async {
  final files =
      (await root.list(followLinks: false).toList())
          .whereType<File>()
          .where(
            (file) => file.uri.pathSegments.last != documentAppStorageLockName,
          )
          .toList()
        ..sort((left, right) => left.path.compareTo(right.path));
  return [
    for (final file in files)
      {
        'path': file.path,
        'bytes': await file.length(),
        'sha256': sha256.convert(await file.readAsBytes()).toString(),
      },
  ];
}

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

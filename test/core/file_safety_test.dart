import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:document_app/core/document_app_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory temporaryRoot;
  late Directory sandbox;
  late SandboxFileService service;

  setUp(() async {
    temporaryRoot = await Directory.systemTemp.createTemp(
      'document-app-storage-safety-',
    );
    sandbox = Directory(
      '${temporaryRoot.path}${Platform.pathSeparator}sandbox',
    );
    await sandbox.create();
    service = SandboxFileService(root: sandbox);
  });

  tearDown(() async {
    if (await temporaryRoot.exists()) {
      await temporaryRoot.delete(recursive: true);
    }
  });

  FileItem itemAt(String path, String name) => FileItem(
    id: 'fixture-$name',
    name: name,
    type: DocumentFileType.fromFileName(name),
    location: SandboxLocation(path),
    sizeBytes: 1,
    modifiedAt: DateTime.utc(2026),
  );

  test('allows a real nested document inside the canonical root', () async {
    final nested = Directory('${sandbox.path}${Platform.pathSeparator}nested');
    await nested.create();
    final file = File('${nested.path}${Platform.pathSeparator}inside.pdf')
      ..writeAsBytesSync([1, 2, 3]);

    expect(await service.read(itemAt(file.path, 'inside.pdf')), [1, 2, 3]);
    if (Platform.isWindows) {
      final caseAlias = file.path.toUpperCase();
      expect(await service.read(itemAt(caseAlias, 'inside.pdf')), [1, 2, 3]);
    }
  });

  test(
    'sidecar recovery stays sandboxed after its source is removed',
    () async {
      final source = await service.importBytes(
        bytes: [1, 2, 3],
        name: 'draft.docx',
      );
      final sourcePath = (source.location as SandboxLocation).path;
      final legacyRecovery = File('$sourcePath.recovery')
        ..writeAsBytesSync([9, 9, 9]);
      await service.writeSiblingArtifact(
        source,
        suffix: '.recovery',
        bytes: [4, 5, 6],
      );
      final recovery = (await service.siblingArtifactFile(
        source,
        suffix: '.recovery',
      ))!;
      expect(await recovery.readAsBytes(), [4, 5, 6]);
      expect(await legacyRecovery.readAsBytes(), [9, 9, 9]);

      await service.delete(source);
      await service.deleteSiblingArtifacts(
        source,
        suffixes: const ['.recovery', '.recovery.tmp', '.recovery.bak'],
      );
      expect(await recovery.exists(), isFalse);
      expect(await legacyRecovery.readAsBytes(), [9, 9, 9]);

      final outside = File(
        '${temporaryRoot.path}${Platform.pathSeparator}sentinel.docx',
      )..writeAsBytesSync([10, 20, 30]);
      final outsideItem = itemAt(outside.path, 'sentinel.docx');
      await expectLater(
        service.writeSiblingArtifact(
          outsideItem,
          suffix: '.recovery',
          bytes: [99],
        ),
        throwsA(isA<PermissionFailure>()),
      );
      await expectLater(
        service.deleteSiblingArtifacts(
          outsideItem,
          suffixes: const ['.recovery'],
        ),
        throwsA(isA<PermissionFailure>()),
      );
      expect(await outside.readAsBytes(), [10, 20, 30]);
      await expectLater(
        service.deleteSiblingArtifacts(
          source,
          suffixes: const [r'..\\outside'],
        ),
        throwsA(isA<FormatException>()),
      );
    },
  );

  if (Platform.isWindows) {
    test(
      'case-insensitive rename collision preserves both documents',
      () async {
        final first = await service.importBytes(
          bytes: [1, 2, 3],
          name: 'one.pdf',
        );
        final second = await service.importBytes(
          bytes: [8, 9, 10],
          name: 'two.pdf',
        );

        final renamed = await service.rename(first, 'Target.pdf');
        await expectLater(
          service.rename(second, 'target.PDF'),
          throwsA(isA<FormatException>()),
        );

        expect(await service.read(renamed), [1, 2, 3]);
        expect(await service.read(second), [8, 9, 10]);
      },
    );
  }

  test('rejects traversal for read, write, delete and rename', () async {
    final outside = Directory(
      '${temporaryRoot.path}${Platform.pathSeparator}sandbox-backup',
    );
    await outside.create();
    final sentinel = File(
      '${outside.path}${Platform.pathSeparator}sentinel.pdf',
    );
    final escape = [
      sandbox.path,
      'nested',
      '..',
      '..',
      'sandbox-backup',
      'sentinel.pdf',
    ].join(Platform.pathSeparator);
    final escapedItem = itemAt(escape, 'sentinel.pdf');

    await sentinel.writeAsBytes([10, 20, 30]);
    await expectLater(
      service.read(escapedItem),
      throwsA(isA<PermissionFailure>()),
    );
    await expectLater(
      service.write(escapedItem, [99]),
      throwsA(isA<PermissionFailure>()),
    );
    final missingOutside = Directory(
      '${temporaryRoot.path}${Platform.pathSeparator}created-outside',
    );
    final createOutside = itemAt(
      [
        sandbox.path,
        '..',
        'created-outside',
        'new.pdf',
      ].join(Platform.pathSeparator),
      'new.pdf',
    );
    await expectLater(
      service.write(createOutside, [3]),
      throwsA(isA<PermissionFailure>()),
    );
    expect(await missingOutside.exists(), isFalse);
    expect(await sentinel.readAsBytes(), [10, 20, 30]);

    await expectLater(
      service.delete(escapedItem),
      throwsA(isA<PermissionFailure>()),
    );
    await expectLater(
      service.rename(escapedItem, 'renamed.pdf'),
      throwsA(isA<PermissionFailure>()),
    );
    expect(await sentinel.readAsBytes(), [10, 20, 30]);
    expect(
      await File(
        '${sandbox.path}${Platform.pathSeparator}renamed.pdf',
      ).exists(),
      isFalse,
    );
  });

  test(
    'rejects absolute sibling-prefix injection and sandbox root itself',
    () async {
      final outside = Directory(
        '${temporaryRoot.path}${Platform.pathSeparator}sandbox-backup',
      );
      await outside.create();
      final sentinel = File(
        '${outside.path}${Platform.pathSeparator}sentinel.pdf',
      )..writeAsBytesSync([4, 5]);

      await expectLater(
        service.read(itemAt(sentinel.path, 'sentinel.pdf')),
        throwsA(isA<PermissionFailure>()),
      );
      final outsideItem = itemAt(sentinel.path, 'sentinel.pdf');
      await expectLater(
        service.write(outsideItem, [99]),
        throwsA(isA<PermissionFailure>()),
      );
      await expectLater(
        service.delete(outsideItem),
        throwsA(isA<PermissionFailure>()),
      );
      await expectLater(
        service.rename(outsideItem, 'outside-renamed.pdf'),
        throwsA(isA<PermissionFailure>()),
      );
      await expectLater(
        service.read(itemAt(sandbox.path, 'sandbox.pdf')),
        throwsA(isA<PermissionFailure>()),
      );
      expect(await sentinel.readAsBytes(), [4, 5]);
      expect(
        await File(
          '${sandbox.path}${Platform.pathSeparator}outside-renamed.pdf',
        ).exists(),
        isFalse,
      );

      if (!Platform.isWindows) {
        await expectLater(
          service.read(
            itemAt('${sandbox.path}\\nested\\..\\outside.pdf', 'outside.pdf'),
          ),
          throwsA(isA<PermissionFailure>()),
        );
      }

      if (Platform.isWindows) {
        final drive = RegExp(r'^[A-Za-z]:').firstMatch(sandbox.path)!.group(0)!;
        final otherDrive = drive[0].toUpperCase() == 'C' ? 'D:' : 'C:';
        await expectLater(
          service.read(itemAt('$otherDrive\\outside.pdf', 'outside.pdf')),
          throwsA(isA<PermissionFailure>()),
        );
        await expectLater(
          service.read(itemAt(r'\\127.0.0.1\share\outside.pdf', 'outside.pdf')),
          throwsA(isA<PermissionFailure>()),
        );
        final mixedSeparator = itemAt(
          '${sandbox.path}\\nested/../../sandbox-backup/sentinel.pdf',
          'sentinel.pdf',
        );
        await expectLater(
          service.read(mixedSeparator),
          throwsA(isA<PermissionFailure>()),
        );
      }
    },
  );

  test(
    'rejects symlink parent and file targets that resolve outside',
    skip: Platform.isWindows,
    () async {
      final outside = Directory(
        '${temporaryRoot.path}${Platform.pathSeparator}outside',
      );
      await outside.create();
      final sentinel = File(
        '${outside.path}${Platform.pathSeparator}sentinel.pdf',
      )..writeAsBytesSync([7, 8]);
      final link = Link('${sandbox.path}${Platform.pathSeparator}escape');

      try {
        await link.create(outside.path);
      } on FileSystemException {
        // Symlink creation is part of this supported-platform security test.
        rethrow;
      }

      await expectLater(
        service.read(
          itemAt(
            '${link.path}${Platform.pathSeparator}sentinel.pdf',
            'sentinel.pdf',
          ),
        ),
        throwsA(isA<PermissionFailure>()),
      );

      final targetLink = Link(
        '${sandbox.path}${Platform.pathSeparator}linked.pdf',
      );
      await targetLink.create(sentinel.path);
      final linkedItem = itemAt(targetLink.path, 'linked.pdf');
      await expectLater(
        service.read(linkedItem),
        throwsA(isA<PermissionFailure>()),
      );
      await expectLater(
        service.write(linkedItem, [99]),
        throwsA(isA<PermissionFailure>()),
      );
      await expectLater(
        service.delete(linkedItem),
        throwsA(isA<PermissionFailure>()),
      );
      await expectLater(
        service.rename(linkedItem, 'renamed.pdf'),
        throwsA(isA<PermissionFailure>()),
      );
      expect(await sentinel.readAsBytes(), [7, 8]);
    },
  );

  test(
    'same-target simultaneous renames preserve both source contents',
    () async {
      final serviceA = SandboxFileService(root: sandbox);
      final serviceB = SandboxFileService(root: sandbox);
      final first = await serviceA.importBytes(
        bytes: [1, 2, 3],
        name: 'one.pdf',
      );
      final second = await serviceB.importBytes(bytes: [8, 9], name: 'two.pdf');

      final outcomes = await Future.wait([
        _renameOutcome(serviceA, first),
        _renameOutcome(serviceB, second),
      ]);
      final winners = outcomes.where((value) => value.item != null).toList();
      final losers = outcomes.where((value) => value.item == null).toList();

      expect(winners, hasLength(1));
      expect(losers, hasLength(1));
      expect(losers.single.error, isA<FormatException>());
      expect(await serviceA.read(winners.single.item!), isNotEmpty);

      final firstLocation = first.location as SandboxLocation;
      final secondLocation = second.location as SandboxLocation;
      final loser = identical(losers.single.source, first) ? first : second;
      final winner = winners.single.item!;
      expect(
        await serviceA.read(loser),
        identical(loser, first) ? [1, 2, 3] : [8, 9],
      );
      expect(await File(firstLocation.path).exists(), identical(loser, first));
      expect(
        await File(secondLocation.path).exists(),
        identical(loser, second),
      );
      expect(winner.name, 'target.pdf');
      expect(
        await File(
          '${sandbox.path}${Platform.pathSeparator}target.pdf',
        ).readAsBytes(),
        identical(winner.id, first.id) ? [1, 2, 3] : [8, 9],
      );
    },
  );

  test('three-way contention repeatedly has exactly one winner', () async {
    final services = List.generate(3, (_) => SandboxFileService(root: sandbox));
    for (var round = 0; round < 12; round++) {
      final items = await Future.wait([
        for (var index = 0; index < services.length; index++)
          services[index].importBytes(
            bytes: [round, index + 1],
            name: 'r$round-$index.pdf',
          ),
      ]);
      final outcomes = await Future.wait([
        for (var index = 0; index < services.length; index++)
          _renameOutcome(services[index], items[index], 'target-$round.pdf'),
      ]);
      expect(outcomes.where((value) => value.item != null), hasLength(1));
      expect(outcomes.where((value) => value.item == null), hasLength(2));
      for (var index = 0; index < items.length; index++) {
        final expectedToRemain = outcomes[index].item == null;
        expect(
          await File((items[index].location as SandboxLocation).path).exists(),
          expectedToRemain,
        );
        if (expectedToRemain) {
          expect(await services[index].read(items[index]), [round, index + 1]);
        }
      }
      final winner = outcomes.singleWhere((value) => value.item != null).item!;
      final winnerSource = items.singleWhere((value) => value.id == winner.id);
      expect(
        await File((winner.location as SandboxLocation).path).readAsBytes(),
        [round, items.indexOf(winnerSource) + 1],
      );
    }
  });

  test(
    'cross-isolate renames coordinate through the shared OS lock file',
    () async {
      final service = SandboxFileService(root: sandbox);
      final first = await service.importBytes(
        bytes: [91, 1],
        name: 'isolate-a.pdf',
      );
      final second = await service.importBytes(
        bytes: [92, 2],
        name: 'isolate-b.pdf',
      );
      final results = await Future.wait([
        _renameInIsolate(sandbox.path, 'isolate-a.pdf'),
        _renameInIsolate(sandbox.path, 'isolate-b.pdf'),
      ]);

      final winners = results.where((result) => result['success'] == true);
      final losers = results.where((result) => result['success'] == false);
      expect(winners, hasLength(1));
      expect(losers, hasLength(1));
      expect(losers.single['errorType'], 'FormatException');
      final winnerName = winners.single['source'] as String;
      final sourceForLoser = winnerName == 'isolate-a.pdf' ? second : first;
      final winnerBytes = winnerName == 'isolate-a.pdf' ? [91, 1] : [92, 2];
      expect(
        await File(
          '${sandbox.path}${Platform.pathSeparator}target.pdf',
        ).readAsBytes(),
        winnerBytes,
      );
      expect(
        await service.read(sourceForLoser),
        winnerName == 'isolate-a.pdf' ? [92, 2] : [91, 1],
      );
    },
  );

  test('rename racing with import never overwrites either payload', () async {
    final source = await service.importBytes(
      bytes: [31, 32],
      name: 'source.pdf',
    );
    final outcomes = await Future.wait([
      _renameOutcome(service, source, 'shared.pdf'),
      service.importBytes(bytes: [41, 42], name: 'shared.pdf'),
    ]);

    final rename = outcomes[0] as _RenameOutcome;
    final imported = outcomes[1] as FileItem;
    expect(await service.read(rename.item ?? source), [31, 32]);
    expect(await service.read(imported), [41, 42]);
    expect(imported.name, isNot(rename.item?.name));
  });

  test(
    'rename racing with delete leaves a complete, explainable outcome',
    () async {
      final serviceA = SandboxFileService(root: sandbox);
      final serviceB = SandboxFileService(root: sandbox);
      final source = await serviceA.importBytes(
        bytes: [35, 36],
        name: 'race.pdf',
      );
      final outcomes = await Future.wait([
        _renameOutcome(serviceA, source, 'moved.pdf'),
        serviceB.delete(source),
      ]);
      final rename = outcomes.first as _RenameOutcome;

      final moved = rename.item;
      if (moved != null) {
        expect(await serviceA.read(moved), [35, 36]);
        expect(
          await File((source.location as SandboxLocation).path).exists(),
          isFalse,
        );
      } else {
        expect(rename.error, isA<NotFoundFailure>());
        expect(
          await File((source.location as SandboxLocation).path).exists(),
          isFalse,
        );
        expect(
          await File(
            '${sandbox.path}${Platform.pathSeparator}moved.pdf',
          ).exists(),
          isFalse,
        );
      }
    },
  );

  test(
    'rename racing with a save preserves either the old or new full bytes',
    () async {
      final item = await service.importBytes(
        bytes: [45, 46],
        name: 'save-race.pdf',
      );
      final outcomes = await Future.wait([
        _renameOutcome(service, item, 'save-race-moved.pdf'),
        _writeOutcome(service, item, [99, 98]),
      ]);
      final rename = outcomes.first as _RenameOutcome;
      final save = outcomes[1];

      expect(rename.item, isNotNull);
      expect(save == true || save is NotFoundFailure, isTrue);
      final finalBytes = await service.read(rename.item!);
      expect(
        finalBytes,
        anyOf([
          <int>[45, 46],
          <int>[99, 98],
        ]),
      );
      expect(
        await File((item.location as SandboxLocation).path).exists(),
        isFalse,
      );
    },
  );

  test(
    'failed rename commit rolls binary back and leaves source metadata usable',
    () async {
      final original = await service.importBytes(
        bytes: [51, 52],
        name: 'original.pdf',
      );
      await expectLater(
        service.rename(
          original,
          'renamed.pdf',
          commit: (_) async => throw StateError('synthetic repository failure'),
        ),
        throwsA(isA<StateError>()),
      );

      expect(await service.read(original), [51, 52]);
      expect(
        await File(
          '${sandbox.path}${Platform.pathSeparator}renamed.pdf',
        ).exists(),
        isFalse,
      );
    },
  );

  test('invalid rename releases coordination for a later operation', () async {
    final item = await service.importBytes(bytes: [61], name: 'retry.pdf');
    await expectLater(
      service.rename(item, '../escape.pdf'),
      throwsFormatException,
    );
    final renamed = await service.rename(item, 'safe.pdf');
    expect(await service.read(renamed), [61]);
  });

  test(
    'a stale save after rename cannot recreate the old source path',
    () async {
      final item = await service.importBytes(
        bytes: [71, 72],
        name: 'saved.pdf',
      );
      final renamed = await service.rename(item, 'moved.pdf');

      await expectLater(
        service.write(item, [99]),
        throwsA(isA<NotFoundFailure>()),
      );
      expect(await service.read(renamed), [71, 72]);
      expect(
        await File((item.location as SandboxLocation).path).exists(),
        isFalse,
      );
    },
  );

  test('rename waits for an in-flight coordinated file operation', () async {
    final item = await service.importBytes(
      bytes: [81, 82, 83],
      name: 'opened.pdf',
    );
    final entered = Completer<void>();
    final release = Completer<void>();
    final openOperation = service.withExistingFile(item, (file) async {
      entered.complete();
      await release.future;
      return file.readAsBytes();
    });
    await entered.future;

    var renameFinished = false;
    final renameOperation = service.rename(item, 'opened-renamed.pdf').then((
      renamed,
    ) {
      renameFinished = true;
      return renamed;
    });
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(renameFinished, isFalse);

    release.complete();
    expect(await openOperation, [81, 82, 83]);
    final renamed = await renameOperation;
    expect(await service.read(renamed), [81, 82, 83]);
  });

  test(
    'samples storage operation latency without a timing threshold',
    () async {
      const iterations = 25;
      final payload = List<int>.generate(4096, (index) => index % 251);
      final rssBefore = ProcessInfo.currentRss;
      var item = await service.importBytes(bytes: payload, name: 'sample.pdf');
      await service.read(item);
      await service.write(item, payload);

      final readMicros = <int>[];
      final writeMicros = <int>[];
      final renameMicros = <int>[];
      final contentionMicros = <int>[];
      for (var index = 0; index < iterations; index++) {
        var watch = Stopwatch()..start();
        expect((await service.read(item)).length, payload.length);
        watch.stop();
        readMicros.add(watch.elapsedMicroseconds);

        watch = Stopwatch()..start();
        await service.write(item, payload);
        watch.stop();
        writeMicros.add(watch.elapsedMicroseconds);

        watch = Stopwatch()..start();
        item = await service.rename(item, 'sample-$index.pdf');
        watch.stop();
        renameMicros.add(watch.elapsedMicroseconds);
      }

      final firstService = SandboxFileService(root: sandbox);
      final secondService = SandboxFileService(root: sandbox);
      for (var index = 0; index < 10; index++) {
        final first = await firstService.importBytes(
          bytes: [1, index],
          name: 'contender-a-$index.pdf',
        );
        final second = await secondService.importBytes(
          bytes: [2, index],
          name: 'contender-b-$index.pdf',
        );
        final watch = Stopwatch()..start();
        final outcomes = await Future.wait([
          _renameOutcome(firstService, first, 'target-$index.pdf'),
          _renameOutcome(secondService, second, 'target-$index.pdf'),
        ]);
        watch.stop();
        contentionMicros.add(watch.elapsedMicroseconds);
        expect(outcomes.where((outcome) => outcome.item != null), hasLength(1));
        expect(
          outcomes.where((outcome) => outcome.error != null),
          hasLength(1),
        );
      }

      int median(List<int> values) {
        final sorted = List<int>.of(values)..sort();
        return sorted[sorted.length ~/ 2];
      }

      final lockFile = File(
        '${sandbox.path}${Platform.pathSeparator}$documentAppStorageLockName',
      );
      final rssDelta = ProcessInfo.currentRss - rssBefore;
      // Informational measurements only: machine load and GC vary by run.
      // ignore: avoid_print
      print(
        '[StoragePerf][${Platform.operatingSystem}] '
        'iterations=$iterations payloadBytes=${payload.length} '
        'medianUs(read=${median(readMicros)},write=${median(writeMicros)},'
        'rename=${median(renameMicros)},twoServiceContention='
        '${median(contentionMicros)}) rssDeltaBytes=$rssDelta '
        'lockFileBytes=${await lockFile.length()}',
      );
    },
  );
}

Future<_RenameOutcome> _renameOutcome(
  SandboxFileService service,
  FileItem source, [
  String name = 'target.pdf',
]) async {
  try {
    return _RenameOutcome(
      item: await service.rename(source, name),
      source: source,
    );
  } on Object catch (error) {
    return _RenameOutcome(source: source, error: error);
  }
}

Future<Object> _writeOutcome(
  SandboxFileService service,
  FileItem source,
  List<int> bytes,
) async {
  try {
    await service.write(source, bytes);
    return true;
  } on Object catch (error) {
    return error;
  }
}

final class _RenameOutcome {
  const _RenameOutcome({required this.source, this.item, this.error});

  final FileItem source;
  final FileItem? item;
  final Object? error;
}

Future<Map<Object?, Object?>> _renameInIsolate(
  String rootPath,
  String sourceName,
) async {
  final receivePort = ReceivePort();
  final isolate = await Isolate.spawn<List<Object?>>(_renameIsolateEntry, [
    receivePort.sendPort,
    rootPath,
    sourceName,
  ]);
  try {
    return await receivePort.first.timeout(const Duration(seconds: 10))
        as Map<Object?, Object?>;
  } finally {
    receivePort.close();
    isolate.kill(priority: Isolate.immediate);
  }
}

void _renameIsolateEntry(List<Object?> arguments) async {
  final sendPort = arguments[0] as SendPort;
  final rootPath = arguments[1] as String;
  final sourceName = arguments[2] as String;
  final sourcePath = '$rootPath${Platform.pathSeparator}$sourceName';
  final item = FileItem(
    id: sourceName,
    name: sourceName,
    type: DocumentFileType.pdf,
    location: SandboxLocation(sourcePath),
    sizeBytes: 1,
    modifiedAt: DateTime.utc(2026),
  );
  try {
    await SandboxFileService(
      root: Directory(rootPath),
    ).rename(item, 'target.pdf');
    sendPort.send({'success': true, 'source': sourceName});
  } on Object catch (error) {
    sendPort.send({
      'success': false,
      'source': sourceName,
      'errorType': error.runtimeType.toString(),
    });
  }
}

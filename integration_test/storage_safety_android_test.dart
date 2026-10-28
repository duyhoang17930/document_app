import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Android sandbox rejects traversal and coordinates concurrent renames',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('Storage safety'))),
      );
      final container = await Directory.systemTemp.createTemp(
        'documentapp-storage-safety-',
      );
      final root = Directory('${container.path}${Platform.pathSeparator}files');
      final library = LocalDocumentLibrary(root: root);
      try {
        final firstService = (await library.initializeForDisplay())!;
        final secondService = SandboxFileService(root: root);
        final first = await firstService.importBytes(
          bytes: [1, 2, 3],
          name: 'one.pdf',
        );
        final second = await secondService.importBytes(
          bytes: [8, 9, 10],
          name: 'two.pdf',
        );
        await library.repository.save(first);
        await library.repository.save(second);

        final firstPath = (first.location as SandboxLocation).path;
        final firstBytesBefore = await firstService.read(first);
        final firstRecordBefore = await library.repository.findById(first.id);
        final entriesBefore =
            (await root
                  .list(followLinks: false)
                  .map((entry) => entry.path)
                  .toList())
              ..sort();
        var noOpCommitCalls = 0;
        final noOp = await firstService.rename(
          first,
          first.name,
          commit: (renamed) async {
            noOpCommitCalls++;
            await library.repository.save(renamed);
          },
        );
        expect(identical(noOp, first), isTrue);
        expect(noOpCommitCalls, 0);
        expect(await firstService.read(noOp), firstBytesBefore);
        expect(
          sha256.convert(await firstService.read(noOp)),
          sha256.convert(firstBytesBefore),
        );
        final firstRecordAfter = await library.repository.findById(first.id);
        expect(firstRecordBefore, isNotNull);
        expect(firstRecordAfter, isNotNull);
        expect(firstRecordAfter?.name, firstRecordBefore?.name);
        expect(
          (firstRecordAfter!.location as SandboxLocation).path,
          (firstRecordBefore!.location as SandboxLocation).path,
        );
        expect(firstRecordAfter.modifiedAt, firstRecordBefore.modifiedAt);
        final entriesAfter =
            (await root
                  .list(followLinks: false)
                  .map((entry) => entry.path)
                  .toList())
              ..sort();
        expect(entriesAfter, entriesBefore);
        expect(await File(firstPath).readAsBytes(), firstBytesBefore);

        final outside = File(
          '${container.path}${Platform.pathSeparator}sentinel.pdf',
        )..writeAsBytesSync([21, 22, 23]);
        final outsideHash = sha256.convert(await outside.readAsBytes());
        final externalItem = first.copyWith(
          name: 'sentinel.pdf',
          location: SandboxLocation(outside.path),
          sizeBytes: 3,
        );
        var rejectedCommitCalls = 0;
        await expectLater(
          firstService.rename(
            externalItem,
            externalItem.name,
            commit: (_) async => rejectedCommitCalls++,
          ),
          throwsA(isA<PermissionFailure>()),
        );
        expect(rejectedCommitCalls, 0);
        expect(sha256.convert(await outside.readAsBytes()), outsideHash);
        expect(await outside.readAsBytes(), [21, 22, 23]);

        final escaped = first.copyWith(
          name: 'sentinel.pdf',
          location: SandboxLocation(
            '${root.path}${Platform.pathSeparator}..'
            '${Platform.pathSeparator}sentinel.pdf',
          ),
          sizeBytes: 3,
        );
        await expectLater(
          firstService.rename(escaped, escaped.name),
          throwsA(isA<PermissionFailure>()),
        );
        expect(await outside.readAsBytes(), [21, 22, 23]);

        final linkedParent = Link(
          '${root.path}${Platform.pathSeparator}linked-parent',
        );
        await linkedParent.create(container.path);
        final parentEscape = first.copyWith(
          name: 'sentinel.pdf',
          location: SandboxLocation(
            '${linkedParent.path}${Platform.pathSeparator}sentinel.pdf',
          ),
          sizeBytes: 3,
        );
        await expectLater(
          firstService.rename(parentEscape, parentEscape.name),
          throwsA(isA<PermissionFailure>()),
        );

        final linkedFile = Link(
          '${root.path}${Platform.pathSeparator}linked-file.pdf',
        );
        await linkedFile.create(outside.path);
        final fileEscape = first.copyWith(
          name: 'linked-file.pdf',
          location: SandboxLocation(linkedFile.path),
          sizeBytes: 3,
        );
        await expectLater(
          firstService.rename(fileEscape, fileEscape.name),
          throwsA(isA<PermissionFailure>()),
        );
        expect(sha256.convert(await outside.readAsBytes()), outsideHash);
        expect(await outside.readAsBytes(), [21, 22, 23]);

        final outcomes = await Future.wait([
          _rename(firstService, first, library.repository.save),
          _rename(secondService, second, library.repository.save),
        ]);
        expect(outcomes.where((value) => value.item != null), hasLength(1));
        expect(outcomes.where((value) => value.item == null), hasLength(1));

        final renamed = outcomes.singleWhere((value) => value.item != null);
        final loser = outcomes.singleWhere((value) => value.item == null);
        expect(loser.error, isA<FormatException>());
        final records = await library.repository.list();
        final winnerRecord = await library.repository.findById(
          renamed.source.id,
        );
        expect(winnerRecord?.name, 'target.pdf');
        expect(records, hasLength(2));
        expect(await firstService.read(renamed.item!), isNotEmpty);
        expect(await firstService.read(loser.source), isNotEmpty);
        await expectLater(
          firstService.write(renamed.source, [99]),
          throwsA(isA<NotFoundFailure>()),
        );
        expect(await outside.readAsBytes(), [21, 22, 23]);
      } finally {
        await library.database.close();
        if (await container.exists()) await container.delete(recursive: true);
      }
    },
  );

  testWidgets(
    'Android atomic saves preserve imported suffix files and owned recovery',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('Sidecar ownership'))),
      );
      final container = await Directory.systemTemp.createTemp(
        'documentapp-sidecar-android-',
      );
      final root = Directory('${container.path}${Platform.pathSeparator}files');
      final library = LocalDocumentLibrary(root: root);
      try {
        final files = (await library.initializeForDisplay())!;
        for (final suffix in ['.bak', '.tmp']) {
          final companion = await files.importBytes(
            bytes: [9, 8, 7],
            name: 'document.txt$suffix',
          );
          final primary = await files.importBytes(
            bytes: [1, 2, 3],
            name: 'document.txt',
          );
          await library.repository.save(companion);
          await library.repository.save(primary);
          expect(primary.name, 'document.txt');

          await files.write(primary, [4, 5, 6]);
          expect(await files.read(primary), [4, 5, 6]);
          expect(await files.read(companion), [9, 8, 7]);
          expect(await library.repository.findById(primary.id), isNotNull);
          expect(await library.repository.findById(companion.id), isNotNull);

          final renamed = await files.rename(
            primary,
            'renamed.txt',
            commit: library.repository.save,
          );
          expect(
            (await library.repository.findById(primary.id))?.name,
            'renamed.txt',
          );
          await files.delete(renamed);
          await library.repository.delete(primary.id);
          expect(await files.read(companion), [9, 8, 7]);
          expect(await library.repository.findById(companion.id), isNotNull);
        }

        final primary = await files.importBytes(
          bytes: [1, 2, 3],
          name: 'sheet.xlsx',
        );
        final importedRecovery = await files.importBytes(
          bytes: [9, 8, 7],
          name: 'sheet.xlsx.recovery',
        );
        await library.repository.save(primary);
        await library.repository.save(importedRecovery);
        await files.writeSiblingArtifact(
          primary,
          suffix: '.recovery',
          bytes: [4, 5, 6],
        );
        final ownedRecovery = (await files.siblingArtifactFile(
          primary,
          suffix: '.recovery',
        ))!;
        expect(await ownedRecovery.readAsBytes(), [4, 5, 6]);
        expect(await files.read(importedRecovery), [9, 8, 7]);

        await files.deleteSiblingArtifacts(
          primary,
          suffixes: const ['.recovery', '.recovery.tmp', '.recovery.bak'],
        );
        expect(await ownedRecovery.exists(), isFalse);
        expect(await files.read(importedRecovery), [9, 8, 7]);
        await files.delete(primary);
        await library.repository.delete(primary.id);
        expect(await files.read(importedRecovery), [9, 8, 7]);
        expect(await library.repository.findById(primary.id), isNull);
        expect(
          await library.repository.findById(importedRecovery.id),
          isNotNull,
        );
      } finally {
        await library.database.close();
        if (await container.exists()) await container.delete(recursive: true);
      }
    },
  );
}

Future<_RenameResult> _rename(
  SandboxFileService files,
  FileItem item,
  Future<void> Function(FileItem) commit,
) async {
  try {
    return _RenameResult(
      source: item,
      item: await files.rename(item, 'target.pdf', commit: commit),
    );
  } on Object catch (error) {
    return _RenameResult(source: item, error: error);
  }
}

final class _RenameResult {
  const _RenameResult({required this.source, this.item, this.error});

  final FileItem source;
  final FileItem? item;
  final Object? error;
}

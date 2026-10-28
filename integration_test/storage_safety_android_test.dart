import 'dart:io';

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

        final outside = File(
          '${container.path}${Platform.pathSeparator}sentinel.pdf',
        )..writeAsBytesSync([21, 22, 23]);
        final escaped = first.copyWith(
          location: SandboxLocation(
            '${root.path}${Platform.pathSeparator}..'
            '${Platform.pathSeparator}sentinel.pdf',
          ),
        );
        await expectLater(
          firstService.read(escaped),
          throwsA(isA<PermissionFailure>()),
        );
        expect(await outside.readAsBytes(), [21, 22, 23]);

        final linkedParent = Link(
          '${root.path}${Platform.pathSeparator}linked-parent',
        );
        await linkedParent.create(container.path);
        final parentEscape = first.copyWith(
          location: SandboxLocation(
            '${linkedParent.path}${Platform.pathSeparator}sentinel.pdf',
          ),
        );
        await expectLater(
          firstService.read(parentEscape),
          throwsA(isA<PermissionFailure>()),
        );

        final linkedFile = Link(
          '${root.path}${Platform.pathSeparator}linked-file.pdf',
        );
        await linkedFile.create(outside.path);
        final fileEscape = first.copyWith(
          location: SandboxLocation(linkedFile.path),
        );
        await expectLater(
          firstService.read(fileEscape),
          throwsA(isA<PermissionFailure>()),
        );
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

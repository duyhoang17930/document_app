import 'dart:io';

import 'package:document_app/core/document_app_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  late SandboxFileService files;
  late DocumentAppDatabase database;
  late DriftFileRepository repository;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('atomic-sidecar-ownership-');
    files = SandboxFileService(root: root);
    database = DocumentAppDatabase.memory();
    repository = DriftFileRepository(database);
  });

  tearDown(() async {
    await database.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  for (final suffix in ['.bak', '.tmp']) {
    test(
      'saving a primary preserves an independently imported $suffix',
      () async {
        final primary = await files.importBytes(
          bytes: [1, 2, 3],
          name: 'document.txt',
        );
        final companion = await files.importBytes(
          bytes: [9, 8, 7],
          name: 'document.txt$suffix',
        );
        await repository.save(primary);
        await repository.save(companion);

        await files.write(primary, [4, 5, 6]);

        expect(primary.name, 'document.txt');
        expect(companion.name, 'document.txt$suffix');
        expect(await files.read(primary), [4, 5, 6]);
        expect(await files.read(companion), [9, 8, 7]);
        expect(await repository.findById(primary.id), isNotNull);
        expect(await repository.findById(companion.id), isNotNull);
        expect(await File('${root.path}/document.txt$suffix').readAsBytes(), [
          9,
          8,
          7,
        ]);
      },
    );

    test('an imported $suffix does not reserve the primary filename', () async {
      final companion = await files.importBytes(
        bytes: [9, 8, 7],
        name: 'document.txt$suffix',
      );
      final primary = await files.importBytes(
        bytes: [1, 2, 3],
        name: 'document.txt',
      );
      await repository.save(companion);
      await repository.save(primary);

      await files.write(primary, [4, 5, 6]);

      expect(primary.name, 'document.txt');
      expect(companion.name, 'document.txt$suffix');
      expect(await files.read(primary), [4, 5, 6]);
      expect(await files.read(companion), [9, 8, 7]);
      expect(await repository.findById(primary.id), isNotNull);
      expect(await repository.findById(companion.id), isNotNull);
    });
  }

  test(
    'owned recovery data does not overwrite or delete an imported .recovery file',
    () async {
      final primary = await files.importBytes(
        bytes: [1, 2, 3],
        name: 'sheet.xlsx',
      );
      final companion = await files.importBytes(
        bytes: [9, 8, 7],
        name: 'sheet.xlsx.recovery',
      );
      await repository.save(primary);
      await repository.save(companion);

      await files.writeSiblingArtifact(
        primary,
        suffix: '.recovery',
        bytes: [4, 5, 6],
      );
      final recovery = (await files.siblingArtifactFile(
        primary,
        suffix: '.recovery',
      ))!;
      expect(await recovery.readAsBytes(), [4, 5, 6]);
      expect(await files.read(companion), [9, 8, 7]);

      await files.deleteSiblingArtifacts(
        primary,
        suffixes: const ['.recovery', '.recovery.tmp', '.recovery.bak'],
      );
      expect(await recovery.exists(), isFalse);
      expect(await files.read(companion), [9, 8, 7]);

      await files.delete(primary);
      await repository.delete(primary.id);
      expect(await files.read(companion), [9, 8, 7]);
      expect(await repository.findById(primary.id), isNull);
      expect(await repository.findById(companion.id), isNotNull);
    },
  );

  test(
    'rename and delete preserve independent repeated-suffix files',
    () async {
      final primary = await files.importBytes(
        bytes: [1, 2, 3],
        name: 'draft.txt',
      );
      final companion = await files.importBytes(
        bytes: [9, 8, 7],
        name: 'draft.txt.tmp.bak',
      );
      await repository.save(primary);
      await repository.save(companion);

      final renamed = await files.rename(
        primary,
        'renamed.txt',
        commit: repository.save,
      );
      await files.write(renamed, [4, 5, 6]);
      await files.delete(renamed);
      await repository.delete(primary.id);

      expect(await files.read(companion), [9, 8, 7]);
      expect(await repository.findById(companion.id), isNotNull);
      expect(await repository.findById(primary.id), isNull);
    },
  );
}

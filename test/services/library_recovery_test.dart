import 'dart:convert';
import 'dart:io';

import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;

const _storePrefix = '.documentapp-storage-v1';
const _storeMarker = '.documentapp-storage-owner.json';
const _transactionManifest = 'transaction.json';

void main() {
  late Directory root;
  late File document;
  late File metadata;
  late String records;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('word-library-recovery-');
    document = File('${root.path}/Recovered.docx');
    metadata = File('${root.path}/.document-app-metadata.json');
    records = jsonEncode([
      {
        'id': document.path,
        'name': 'Recovered.docx',
        'path': document.path,
        'type': 'docx',
      },
    ]);
  });
  tearDown(() => root.delete(recursive: true));

  Future<Directory> createOwnedFirstSave(List<int> bytes) async {
    final storage = Directory(path.join(root.path, _storePrefix));
    await storage.create();
    final storagePath = await storage.resolveSymbolicLinks();
    final parentPath = await root.resolveSymbolicLinks();
    await File(path.join(storage.path, _storeMarker)).writeAsString(
      jsonEncode({
        'format': 'documentapp.storage.v1',
        'version': 1,
        'parent': parentPath,
        'directory': storagePath,
      }),
      flush: true,
    );
    final operations = Directory(path.join(storage.path, 'operations'));
    await operations.create();
    const id = 'abcdef0123456789abcdef0123456789';
    final transaction = Directory(path.join(operations.path, id));
    await transaction.create();
    await File(path.join(transaction.path, _transactionManifest)).writeAsString(
      jsonEncode({
        'format': 'documentapp.atomic-write.v1',
        'version': 1,
        'id': id,
        'target': path.join(parentPath, path.basename(document.path)),
      }),
      flush: true,
    );
    await File(path.join(transaction.path, 'payload')).writeAsBytes(bytes);
    return transaction;
  }

  test(
    'startup preserves an ambiguous legacy DOCX backup without adopting it',
    () async {
      final legacyMetadataBackup = File('${metadata.path}.bak')
        ..writeAsStringSync(records);
      final expectedBackupBytes = LocalDocumentFactory.docx(
        text: 'Recovered content',
      );
      final legacyDocumentBackup = File('${document.path}.bak')
        ..writeAsBytesSync(expectedBackupBytes);
      await File('${root.path}/.welcome-initialized').writeAsBytes([1]);
      final library = LocalDocumentLibrary(root: root);
      addTearDown(library.database.close);
      expect(await library.initialize(), isNotNull);
      expect(await library.repository.list(), isEmpty);
      expect(await document.exists(), isFalse);
      expect(
        jsonDecode(await legacyMetadataBackup.readAsString()),
        isA<List>(),
      );
      expect(await legacyDocumentBackup.readAsBytes(), expectedBackupBytes);
    },
  );

  test('startup recovers DOCX from a manifest-owned transaction', () async {
    await metadata.writeAsString(records);
    final bytes = LocalDocumentFactory.docx(text: 'Recovered content');
    final transaction = await createOwnedFirstSave(bytes);
    final library = LocalDocumentLibrary(root: root);
    addTearDown(library.database.close);

    await library.initialize();

    expect((await library.repository.list()).single.id, document.path);
    expect(
      (await const DocxEngine().open(document.uri)).plainText,
      'Recovered content',
    );
    expect(await transaction.exists(), isFalse);
  });

  test('startup retains committed DOCX with stale backup', () async {
    await metadata.writeAsString(records);
    final newestBytes = LocalDocumentFactory.docx(text: 'Newest');
    final olderBytes = LocalDocumentFactory.docx(text: 'Older');
    await document.writeAsBytes(newestBytes);
    await File('${document.path}.bak').writeAsBytes(olderBytes);
    final library = LocalDocumentLibrary(root: root);
    addTearDown(library.database.close);
    await library.initialize();
    expect((await library.repository.list()).single.name, 'Recovered.docx');
    expect((await const DocxEngine().open(document.uri)).plainText, 'Newest');
    expect(await File('${document.path}.bak').readAsBytes(), olderBytes);
  });

  test('metadata cannot initiate recovery outside its library root', () async {
    final outside = await Directory.systemTemp.createTemp(
      'outside-word-library-',
    );
    addTearDown(() => outside.delete(recursive: true));
    final external = File('${outside.path}/external.docx');
    await external.writeAsBytes([80, 75]);
    await File(
      '${external.path}.bak',
    ).writeAsBytes(LocalDocumentFactory.docx());
    await document.writeAsBytes(LocalDocumentFactory.docx());
    await metadata.writeAsString(
      jsonEncode([
        ...(jsonDecode(records) as List),
        {
          'id': external.path,
          'name': 'external.docx',
          'path': external.path,
          'type': 'docx',
        },
      ]),
    );
    final library = LocalDocumentLibrary(root: root);
    addTearDown(library.database.close);
    await library.initialize();
    expect((await library.repository.list()).single.id, document.path);
    expect(await external.readAsBytes(), [80, 75]);
    expect(await File('${external.path}.bak').exists(), isTrue);
  });

  test(
    'unrecoverable document does not erase artifacts or hide other records',
    () async {
      await metadata.writeAsString(records);
      await document.writeAsBytes([80, 75]);
      await File('${document.path}.bak').writeAsBytes([1, 2, 3]);
      final library = LocalDocumentLibrary(root: root);
      addTearDown(library.database.close);
      await library.initialize();
      expect((await library.repository.list()).single.id, document.path);
      expect(await document.readAsBytes(), [80, 75]);
      expect(await File('${document.path}.bak').readAsBytes(), [1, 2, 3]);
    },
  );
}

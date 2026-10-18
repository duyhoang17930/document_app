import 'dart:convert';
import 'dart:io';

import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter_test/flutter_test.dart';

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

  test(
    'startup restores metadata and missing DOCX before filtering library',
    () async {
      await File('${metadata.path}.bak').writeAsString(records);
      await File(
        '${document.path}.bak',
      ).writeAsBytes(LocalDocumentFactory.docx(text: 'Recovered content'));
      final library = LocalDocumentLibrary(root: root);
      addTearDown(library.database.close);
      expect(await library.initialize(), isNotNull);
      expect((await library.repository.list()).single.id, document.path);
      expect(
        (await const DocxEngine().open(document.uri)).plainText,
        'Recovered content',
      );
      expect(jsonDecode(await metadata.readAsString()), isA<List>());
      expect(await File('${document.path}.bak').exists(), isFalse);
      await library.persistMetadata();
      expect(await File('${metadata.path}.tmp').exists(), isFalse);
      expect(await File('${metadata.path}.bak').exists(), isFalse);
    },
  );

  test('startup retains committed DOCX with stale backup', () async {
    await metadata.writeAsString(records);
    await document.writeAsBytes(LocalDocumentFactory.docx(text: 'Newest'));
    await File(
      '${document.path}.bak',
    ).writeAsBytes(LocalDocumentFactory.docx(text: 'Older'));
    final library = LocalDocumentLibrary(root: root);
    addTearDown(library.database.close);
    await library.initialize();
    expect((await library.repository.list()).single.name, 'Recovered.docx');
    expect((await const DocxEngine().open(document.uri)).plainText, 'Newest');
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

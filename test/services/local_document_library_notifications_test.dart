import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/services/local_document_library.dart';

void main() {
  test('library notifies only after a repository mutation succeeds', () async {
    final root = await Directory.systemTemp.createTemp(
      'document-app-library-notifications-',
    );
    addTearDown(() => root.delete(recursive: true));

    final library = LocalDocumentLibrary(root: root);
    await library.initialize();
    var changes = 0;
    library.addListener(() => changes++);

    await library.recordToolUse('annotate');
    expect(changes, 1);
    expect((await library.recentTools()).first, 'annotate');

    final item = await library.fileService!.importBytes(
      bytes: const [1, 2, 3],
      name: 'notification-test.docx',
    );
    await library.repository.save(item);
    expect(changes, 2);
    expect(await library.repository.findById(item.id), isNotNull);

    await library.markOpened(item);
    expect(changes, 3);
    final marked = await library.repository.findById(item.id);
    expect(marked?.lastOpenedAt, isNotNull);
    final recent = await library.repository.list();
    expect(
      recent.first.id,
      item.id,
      reason: recent
          .map((file) => '${file.name}|${file.lastOpenedAt}|${file.modifiedAt}')
          .join('\n'),
    );

    await library.repository.save(item.copyWith(isFavorite: true));
    expect(changes, 4);

    await library.repository.delete(item.id);
    expect(changes, 5);
    expect(await library.repository.findById(item.id), isNull);

    final invalid = FileItem(
      id: '',
      name: 'invalid.docx',
      type: DocumentFileType.docx,
      location: MissingLocation('invalid'),
      sizeBytes: 0,
      modifiedAt: DateTime(2026),
    );
    await expectLater(
      library.repository.save(invalid),
      throwsA(isA<CorruptFileFailure>()),
    );
    expect(changes, 5);
  });
}

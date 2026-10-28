import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:xml/xml.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';
import 'package:document_app/engines/docx/src/docx_file_store.dart';
import 'package:document_app/engines/docx/src/docx_document.dart';
import 'package:document_app/engines/docx/src/drawing/docx_drawing_codec.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_model.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/services/local_document_library.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late WordDraftStore drafts;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('word-drafts-test-');
    drafts = WordDraftStore(root: root);
  });
  tearDown(() async {
    await root.delete(recursive: true);
  });

  test(
    'full DOCX draft restores text, formatting, image, table, ink and opaque parts; source stays unchanged',
    () async {
      final original = LocalDocumentFactory.docx(text: 'Original');
      final source = File('${root.path}/source.docx');
      await source.writeAsBytes(original);
      final model = DocxDocument(
        OoxmlPackage.open(prepareDrawingDocument(original).bytes),
      );
      model.replaceParagraphText(0, 'Draft text');
      model.selectText(0, 0, 5);
      model.toggleBold();
      final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
      );
      model.insertImage(png, 80, 40);
      model.insertTable(2, 2);
      model.package.setPart('custom/opaque.bin', [1, 0, 255]);
      final ink = WordDrawingModel()
        ..strokes.add(
          WordDrawingStroke(
            points: [const Offset(5, 5)],
            color: Colors.red,
            strokeWidth: 3,
          ),
        );
      final snapshot = encodeDrawingDocument((
        model.package.encode(),
        ink.encode(),
        [DrawingPreview('index:0', png, 5, 5, 10, 10)],
      ));
      final hash = wordSourceHash(original);
      await drafts.write(
        documentId: 'stable:id',
        sourceHash: hash,
        session: 'A',
        revision: 3,
        bytes: snapshot,
      );
      expect(await source.readAsBytes(), original);
      final recovered = await drafts.read('stable:id', hash);
      expect(recovered.kind, WordDraftKind.available);
      final prepared = prepareDrawingDocument(recovered.bytes!);
      final reopened = DocxDocument(OoxmlPackage.open(prepared.bytes));
      expect(reopened.plainText, contains('Draft text'));
      expect(reopened.documentXml, contains('<w:b'));
      expect(reopened.imagesIn(reopened.paragraphs.first), isNotEmpty);
      expect(
        reopened.package.readXml('word/document.xml').findAllElements('w:tbl'),
        hasLength(1),
      );
      expect(reopened.package.partBytes('custom/opaque.bin'), [1, 0, 255]);
      expect(
        (WordDrawingModel()..restore(prepared.ink!)).strokes,
        hasLength(1),
      );
      await drafts.discard('stable:id');
      expect((await drafts.read('stable:id', hash)).kind, WordDraftKind.none);
      expect(await source.readAsBytes(), original);
      ink.dispose();
    },
  );

  test(
    'corrupt export preserves a draft and a legacy .tmp path remains user-owned',
    () async {
      final bytes = LocalDocumentFactory.docx(text: 'Good draft');
      Future<void> write(List<int> data, int revision) => drafts.write(
        documentId: 'id',
        sourceHash: 'hash',
        session: 'A',
        revision: revision,
        bytes: Uint8List.fromList(data),
      );
      await write(bytes, 1);
      await expectLater(write([], 2), throwsA(anything));
      expect((await drafts.read('id', 'hash')).revision, 1);
      final target = await drafts.file('id');
      final blocker = Directory('${target.path}.tmp');
      await blocker.create();
      await write(bytes, 2);
      expect((await drafts.read('id', 'hash')).revision, 2);
      expect(await blocker.exists(), isTrue);
      await write(bytes, 3);
      expect((await drafts.read('id', 'hash')).revision, 3);
    },
  );

  test(
    'source mismatch is a conflict, corrupt sidecar does not affect source',
    () async {
      final bytes = LocalDocumentFactory.docx(text: 'Draft');
      await drafts.write(
        documentId: 'id',
        sourceHash: 'old',
        session: 'A',
        revision: 1,
        bytes: bytes,
      );
      expect(
        (await drafts.read('id', 'external')).kind,
        WordDraftKind.conflict,
      );
      final target = await drafts.file('id');
      await target.writeAsBytes([1, 2, 3]);
      expect((await drafts.read('id', 'old')).kind, WordDraftKind.corrupt);
      await drafts.discard('id');
      expect((await drafts.read('id', 'old')).kind, WordDraftKind.none);
    },
  );

  test(
    'an older commit cannot delete a newer draft or a different session',
    () async {
      final bytes = LocalDocumentFactory.docx(text: 'Draft');
      await drafts.write(
        documentId: 'id',
        sourceHash: 'base',
        session: 'new',
        revision: 13,
        bytes: bytes,
      );
      await drafts.discardCovered('id', 'new', 12, 'base');
      expect((await drafts.read('id', 'base')).revision, 13);
      await drafts.discardCovered('id', 'old', 99, 'base');
      expect((await drafts.read('id', 'base')).revision, 13);
      await drafts.discardCovered('id', 'new', 13, 'base');
      expect((await drafts.read('id', 'base')).kind, WordDraftKind.none);
    },
  );

  test(
    'crash after source commit before draft cleanup does not offer an obsolete draft',
    () async {
      final bytes = LocalDocumentFactory.docx(text: 'Draft version');
      await drafts.write(
        documentId: 'id',
        sourceHash: 'base',
        session: 'A',
        revision: 12,
        bytes: bytes,
      );
      final newer = stampWordSnapshot((
        LocalDocumentFactory.docx(text: 'Newer committed'),
        {'A': 13},
      ));
      final source = File('${root.path}/committed.docx');
      await const DocxFileStore().write(source.uri, newer);
      expect(
        (await drafts.read(
          'id',
          wordSourceHash(newer),
          sourceBytes: await source.readAsBytes(),
        )).kind,
        WordDraftKind.none,
      );
      final nextSession = stampWordSnapshot((newer, {'B': 1}));
      expect(
        (await drafts.read(
          'id',
          wordSourceHash(nextSession),
          sourceBytes: nextSession,
        )).kind,
        WordDraftKind.none,
      );
      expect(
        DocxDocument(OoxmlPackage.open(await source.readAsBytes())).plainText,
        'Newer committed',
      );
    },
  );
  test(
    'undo back to the committed source supersedes a previous dirty draft',
    () async {
      final source = LocalDocumentFactory.docx(text: 'Original');
      final hash = wordSourceHash(source);
      await drafts.write(
        documentId: 'id',
        sourceHash: hash,
        session: 'A',
        revision: 1,
        bytes: LocalDocumentFactory.docx(text: 'Undone edits'),
      );
      await drafts.write(
        documentId: 'id',
        sourceHash: hash,
        session: 'A',
        revision: 2,
        bytes: stampWordSnapshot((source, {'A': 2})),
        dirty: false,
      );
      expect(
        (await drafts.read('id', hash, sourceBytes: source)).kind,
        WordDraftKind.none,
      );
    },
  );
}

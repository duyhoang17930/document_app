import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/services/pdf_word/pdf_word_publisher.dart';
import 'package:document_app/src/services/pdf_word/pdf_word_model.dart';
import 'package:document_app/src/services/pdf_word/pdf_word_writer.dart';

class MemoryRecords implements FileRepository {
  final values = <String, FileItem>{};
  void Function()? afterSave;
  @override
  Future<void> save(FileItem item) async {
    values[item.id] = item;
    afterSave?.call();
  }

  @override
  Future<void> delete(String id) async {
    values.remove(id);
  }

  @override
  Future<FileItem?> findById(String id) async => values[id];
  @override
  Future<List<FileItem>> list({
    String? query,
    DocumentFileType? type,
    String? folderId,
    bool favoritesOnly = false,
  }) async => values.values.toList();
}

void main() {
  final bytes = buildPdfWordDocument([
    const WordPage(600, 800, PdfWordPageKind.text, [
      WordParagraph(WordBox(10, 10, 100, 20), [WordRun('Editable Việt')]),
    ]),
  ]);
  test(
    'unique publication validates staged DOCX and rollback covers cancel/metadata failure',
    () async {
      final root = await Directory.systemTemp.createTemp('pdf-word-publish-');
      addTearDown(() => root.delete(recursive: true));
      final files = SandboxFileService(root: root), records = MemoryRecords();
      var fail = false;
      final publisher = PdfWordPublisher(
        files: files,
        repository: records,
        persistMetadata: () async {
          if (fail) throw StateError('metadata fixture');
        },
      );
      final first = await publisher.save(
        bytes,
        'Report.docx',
        PdfWordCancellation(),
      );
      final second = await publisher.save(
        bytes,
        'Report.docx',
        PdfWordCancellation(),
      );
      expect(first.name, isNot(second.name));
      expect(await files.read(first), bytes);
      fail = true;
      await expectLater(
        publisher.save(bytes, 'Failed.docx', PdfWordCancellation()),
        throwsStateError,
      );
      expect(records.values, hasLength(2));
      fail = false;
      final cancel = PdfWordCancellation();
      records.afterSave = cancel.cancel;
      await expectLater(
        publisher.save(bytes, 'Cancel.docx', cancel),
        throwsA(isA<PdfWordCancelled>()),
      );
      expect(records.values, hasLength(2));
      final entries = await root
          .list(recursive: true)
          .where((e) => e is File)
          .toList();
      expect(entries.where((e) => e.path.endsWith('.docx')), hasLength(2));
      expect(
        entries.any((e) => e.path.endsWith('.tmp') || e.path.endsWith('.bak')),
        isFalse,
      );
      records.afterSave = null;
      final retry = await publisher.save(
        bytes,
        'Retry.docx',
        PdfWordCancellation(),
      );
      expect(retry.type, DocumentFileType.docx);
      expect(records.values, hasLength(3));
    },
  );
  test('invalid bytes and pre-cancel never create a file', () async {
    final root = await Directory.systemTemp.createTemp('pdf-word-reject-');
    addTearDown(() => root.delete(recursive: true));
    final records = MemoryRecords();
    final publisher = PdfWordPublisher(
      files: SandboxFileService(root: root),
      repository: records,
      persistMetadata: () async {},
    );
    await expectLater(
      publisher.save(
        bytes.sublist(0, 20),
        'Broken.docx',
        PdfWordCancellation(),
      ),
      throwsA(anything),
    );
    final cancel = PdfWordCancellation()..cancel();
    await expectLater(
      publisher.save(bytes, 'Cancelled.docx', cancel),
      throwsA(isA<PdfWordCancelled>()),
    );
    expect(records.values, isEmpty);
    expect(await root.list().toList(), isEmpty);
  });
}

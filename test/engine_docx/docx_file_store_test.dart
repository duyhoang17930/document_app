import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;

const _atomicStoragePrefix = '.documentapp-storage-v1';
const _atomicStorageMarker = '.documentapp-storage-owner.json';
const _atomicTransactionManifest = 'transaction.json';

void main() {
  late Directory root;
  late File source;
  late DocxFileStore store;
  late DocxEngine engine;
  late Uint8List original;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('word-persistence-');
    source = File('${root.path}/source.docx');
    original = LocalDocumentFactory.docx(text: 'Original');
    await source.writeAsBytes(original);
    store = DocxFileStore(exportDirectory: Directory('${root.path}/exports'));
    engine = DocxEngine(store: store);
  });
  tearDown(() => root.delete(recursive: true));

  test('save validates, commits, and opens the edited document', () async {
    final model = await engine.open(source.uri);
    model.replaceParagraphText(0, 'Edited');
    await engine.save(model, source.uri);
    expect((await engine.open(source.uri)).plainText, 'Edited');
    expect(await File('${source.path}.bak').exists(), isFalse);
    expect(await File('${source.path}.tmp').exists(), isFalse);
  });

  test('a stale editor save cannot recreate a document after rename', () async {
    final model = await engine.open(source.uri);
    model.replaceParagraphText(0, 'Edited while open');
    final files = SandboxFileService(root: root);
    final item = FileItem(
      id: 'source-docx',
      name: source.uri.pathSegments.last,
      type: DocumentFileType.docx,
      location: SandboxLocation(source.path),
      sizeBytes: original.length,
      modifiedAt: DateTime.now(),
    );
    final renamed = await files.rename(item, 'renamed.docx');

    await expectLater(
      files.withExistingFile(item, (_) => engine.save(model, source.uri)),
      throwsA(isA<NotFoundFailure>()),
    );
    expect(
      await File((renamed.location as SandboxLocation).path).readAsBytes(),
      original,
    );
    expect(await source.exists(), isFalse);
  });

  test(
    'invalid document bytes leave the original intact and allow retry',
    () async {
      await expectLater(
        store.write(source.uri, Uint8List.fromList([80, 75])),
        throwsA(anything),
      );
      expect(await source.readAsBytes(), original);
      await store.write(source.uri, LocalDocumentFactory.docx(text: 'Retry'));
      expect((await engine.open(source.uri)).plainText, 'Retry');
    },
  );

  test('engine save rejects broken XML without replacing the source', () async {
    final model = await engine.open(source.uri);
    model.package.setPart('word/document.xml', utf8.encode('<invalid/>'));
    await expectLater(engine.save(model, source.uri), throwsFormatException);
    expect(await source.readAsBytes(), original);
  });

  test(
    'open restores a valid backup when the source was interrupted',
    () async {
      await source.writeAsBytes([80, 75]);
      await _createOwnedTransaction(source, payload: [1, 2], backup: original);
      expect((await engine.open(source.uri)).plainText, 'Original');
      expect(await source.readAsBytes(), original);
    },
  );

  test('mobile read restores a missing source from backup', () async {
    await source.delete();
    await _createOwnedTransaction(source, backup: original);
    expect(await store.read(source.uri), original);
    expect(await source.exists(), isTrue);
  });

  test('open keeps a completed save when old backup remains', () async {
    await File('${source.path}.bak').writeAsBytes(original);
    final committed = LocalDocumentFactory.docx(text: 'Committed');
    await source.writeAsBytes(committed);
    expect((await engine.open(source.uri)).plainText, 'Committed');
    expect(await File('${source.path}.bak').readAsBytes(), original);
    expect(await source.readAsBytes(), committed);
  });

  test('opening an empty document never silently replaces it', () async {
    await source.writeAsBytes([]);
    await expectLater(store.read(source.uri), throwsA(anything));
    expect(await source.length(), 0);
  });

  test(
    'snapshot captures parts before compression and subsequent editing',
    () async {
      final model = await engine.open(source.uri);
      final pending = store.snapshot(model.package);
      model.replaceParagraphText(0, 'Later edit');
      final saved = DocxDocument(OoxmlPackage.open(await pending));
      expect(saved.plainText, 'Original');
      expect(model.plainText, 'Later edit');
    },
  );

  test(
    'export creates distinct validated copies and preserves the source',
    () async {
      final model = await engine.open(source.uri);
      model.replaceParagraphText(0, 'Exported edit');
      final first = await engine.export(model, 'DOCX');
      final second = await engine.export(model, 'docx');
      expect(first, isNot(second));
      expect((await engine.open(first)).plainText, 'Exported edit');
      expect((await engine.open(second)).plainText, 'Exported edit');
      expect(await source.readAsBytes(), original);
      await expectLater(
        engine.export(model, 'pdf'),
        throwsA(isA<UnsupportedFileFailure>()),
      );
    },
  );

  test('save as keeps source intact and appends the DOCX extension', () async {
    final files = SandboxFileService(root: Directory('${root.path}/copies'));
    final edited = LocalDocumentFactory.docx(text: 'Copy');
    final first = await store.saveAs(files, bytes: edited, name: 'Report');
    final second = await store.saveAs(files, bytes: edited, name: 'Report');
    expect(first.name, 'Report.docx');
    expect(second.name, 'Report (1).docx');
    expect(first.type, DocumentFileType.docx);
    expect(await files.read(first), edited);
    expect(await source.readAsBytes(), original);
    await expectLater(
      store.saveAs(files, bytes: Uint8List(0), name: 'Broken'),
      throwsA(anything),
    );
    expect(await File('${root.path}/copies/Broken.docx').exists(), isFalse);
  });

  test(
    'missing main content type and unresolved relationships are rejected',
    () {
      final noType = OoxmlPackage.open(original);
      noType.patchXml('[Content_Types].xml', (xml) {
        xml.rootElement.children.removeWhere(
          (node) => node.toXmlString().contains('/word/document.xml'),
        );
      });
      expect(() => validateDocxBytes(noType.encode()), throwsFormatException);
      final missingTarget = OoxmlPackage.open(original);
      missingTarget.patchXml('_rels/.rels', (xml) {
        xml.rootElement.childElements.single.setAttribute(
          'Target',
          'missing.xml',
        );
      });
      expect(() => validateDocxBytes(missingTarget.encode()), throwsStateError);
    },
  );

  test('CRC rejects corrupted payload even when XML remains well formed', () {
    final package = OoxmlPackage.open(original);
    final archive = Archive();
    for (final name in package.partNames) {
      final content = package.partBytes(name);
      archive.addFile(ArchiveFile.noCompress(name, content.length, content));
    }
    final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
    final text = latin1.decode(bytes);
    final offset = text.indexOf('Original');
    expect(offset, greaterThan(0));
    bytes[offset] = 'X'.codeUnitAt(0);
    expect(() => validateDocxBytes(bytes), throwsA(isA<CorruptFileFailure>()));
  });
}

Future<Directory> _createOwnedTransaction(
  File destination, {
  List<int>? payload,
  List<int>? backup,
}) async {
  final storage = Directory(
    path.join(destination.parent.path, _atomicStoragePrefix),
  );
  await storage.create();
  final storagePath = await storage.resolveSymbolicLinks();
  final parentPath = await destination.parent.resolveSymbolicLinks();
  await File(path.join(storage.path, _atomicStorageMarker)).writeAsString(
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
  const id = 'fedcba9876543210fedcba9876543210';
  final transaction = Directory(path.join(operations.path, id));
  await transaction.create();
  await File(
    path.join(transaction.path, _atomicTransactionManifest),
  ).writeAsString(
    jsonEncode({
      'format': 'documentapp.atomic-write.v1',
      'version': 1,
      'id': id,
      'target': path.join(parentPath, path.basename(destination.path)),
    }),
    flush: true,
  );
  if (payload != null) {
    await File(path.join(transaction.path, 'payload')).writeAsBytes(payload);
  }
  if (backup != null) {
    await File(path.join(transaction.path, 'backup')).writeAsBytes(backup);
  }
  return transaction;
}

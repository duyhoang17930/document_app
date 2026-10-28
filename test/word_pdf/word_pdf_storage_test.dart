import 'dart:io';
import 'package:path/path.dart' as path;
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_codec.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_publisher.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

Future<Uint8List> testPdf(String text, {bool landscape = false}) async {
  final font = pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
  );
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font));
  doc.addPage(
    pw.Page(
      pageFormat: landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
      build: (_) => pw.Text(text),
    ),
  );
  return doc.save();
}

class _Repository implements FileRepository {
  final values = <String, FileItem>{};
  @override
  Future<List<FileItem>> list({
    String? query,
    DocumentFileType? type,
    String? folderId,
    bool favoritesOnly = false,
  }) async => values.values.toList();
  @override
  Future<FileItem?> findById(String id) async => values[id];
  @override
  Future<void> save(FileItem item) async {
    values[item.id] = item;
  }

  @override
  Future<void> delete(String id) async {
    values.remove(id);
  }
}

Future<List<String>> _storageContractViolations(
  Directory directory,
  _Repository repository, {
  Map<String, int> expectedFiles = const {documentAppStorageLockName: 0},
  Set<String> expectedRepositoryIds = const {},
}) async {
  final violations = <String>[];
  final entries = await directory.list(followLinks: false).toList();
  final foundNames = <String>{};

  for (final entry in entries) {
    final name = path.basename(entry.path);
    foundNames.add(name);
    if (!expectedFiles.containsKey(name)) {
      violations.add('unexpected filesystem entry: ${entry.path}');
      continue;
    }

    final type = await FileSystemEntity.type(entry.path, followLinks: false);
    if (type != FileSystemEntityType.file) {
      violations.add('expected a regular file at ${entry.path}, found $type');
      continue;
    }

    final length = await File(entry.path).length();
    final expectedLength = expectedFiles[name]!;
    if (length != expectedLength) {
      violations.add(
        'unexpected byte length at ${entry.path}: $length, expected $expectedLength',
      );
    }
  }

  for (final expectedName in expectedFiles.keys) {
    if (!foundNames.contains(expectedName)) {
      violations.add(
        'missing expected file: ${path.join(directory.path, expectedName)}',
      );
    }
  }

  final rows = await repository.list();
  final rowIds = rows.map((item) => item.id).toList()..sort();
  final expectedIds = expectedRepositoryIds.toList()..sort();
  if (rowIds.length != expectedIds.length ||
      !expectedIds.every(rowIds.contains)) {
    violations.add(
      'repository rows were ${rows.map((item) => '${item.id}:${item.name}').toList()}, '
      'expected IDs $expectedIds',
    );
  }

  return violations;
}

Future<void> _expectStorageContract(
  Directory directory,
  _Repository repository, {
  Map<String, int> expectedFiles = const {documentAppStorageLockName: 0},
  Set<String> expectedRepositoryIds = const {},
}) async {
  final violations = await _storageContractViolations(
    directory,
    repository,
    expectedFiles: expectedFiles,
    expectedRepositoryIds: expectedRepositoryIds,
  );
  expect(
    violations,
    isEmpty,
    reason: 'Storage cleanup contract violations:\n${violations.join('\n')}',
  );
}

class _CorruptFiles implements FileService {
  _CorruptFiles(this.storage);
  final FileService storage;
  @override
  Future<FileItem> importBytes({
    required List<int> bytes,
    required String name,
    FileBytesValidator? validate,
  }) => storage.importBytes(
    bytes: [37, 80, 68, 70],
    name: name,
    validate: validate,
  );
  @override
  Future<List<int>> read(FileItem item) => storage.read(item);
  @override
  Future<void> write(FileItem item, List<int> bytes) =>
      storage.write(item, bytes);
  @override
  Future<void> delete(FileItem item) => storage.delete(item);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('merging keeps text layers, page order and mixed page sizes', () async {
    final result = assembleWordPdfPages([
      await testPdf('Đầu – Tiếng Việt'),
      await testPdf('Giữa – Ω', landscape: true),
      await testPdf('Cuối – Đặng Thị Ánh'),
    ]);
    expect(validateWordPdf(result), 3);
    final doc = sf.PdfDocument(inputBytes: result);
    final text = sf.PdfTextExtractor(doc).extractText();
    expect(text.indexOf('Đầu'), lessThan(text.indexOf('Giữa')));
    expect(text.indexOf('Giữa'), lessThan(text.indexOf('Cuối')));
    expect(doc.pages[1].size.width, greaterThan(doc.pages[1].size.height));
    doc.dispose();
  });
  test('invalid PDFs and unexpected extra print pages are rejected', () async {
    expect(
      () => validateWordPdf(Uint8List.fromList([37, 80, 68, 70])),
      throwsA(anything),
    );
    final twoPages = assembleWordPdfPages([
      await testPdf('One'),
      await testPdf('Two'),
    ]);
    expect(() => assembleWordPdfPages([twoPages]), throwsFormatException);
  });
  test(
    'publish validates staged bytes and never overwrites an existing output',
    () async {
      final dir = await Directory.systemTemp.createTemp('word-pdf-publish-');
      addTearDown(() => dir.delete(recursive: true));
      final files = SandboxFileService(root: dir);
      final repository = _Repository();
      final store = WordPdfPublisher(
        files: files,
        repository: repository,
        persistMetadata: () async {},
      );
      final a = await testPdf('First');
      final b = await testPdf('Second');
      final first = await store.save(a, 'Report.pdf', WordPdfCancellation());
      final second = await store.save(b, 'Report.pdf', WordPdfCancellation());
      expect(first.name, 'Report.pdf');
      expect(second.name, isNot(first.name));
      expect(await files.read(first), a);
      expect(await files.read(second), b);
      expect(await repository.list(), hasLength(2));
      expect(
        (await dir.list().toList()).any(
          (f) => f.path.endsWith('.tmp') || f.path.endsWith('.bak'),
        ),
        isFalse,
      );
    },
  );
  test(
    'corrupt staging and metadata failure publish no result, then retry succeeds',
    () async {
      final dir = await Directory.systemTemp.createTemp('word-pdf-failure-');
      addTearDown(() => dir.delete(recursive: true));
      final files = SandboxFileService(root: dir);
      final repository = _Repository();
      final bytes = await testPdf('Complete');
      final sourceSnapshot = Uint8List.fromList(bytes);
      final corrupt = WordPdfPublisher(
        files: _CorruptFiles(files),
        repository: repository,
        persistMetadata: () async {},
      );
      await expectLater(
        corrupt.save(bytes, 'Bad.pdf', WordPdfCancellation()),
        throwsA(anything),
      );
      expect(bytes, sourceSnapshot);
      await _expectStorageContract(dir, repository);

      final fail = WordPdfPublisher(
        files: files,
        repository: repository,
        persistMetadata: () async {
          throw const FileSystemException('Storage failed');
        },
      );
      await expectLater(
        fail.save(bytes, 'Retry.pdf', WordPdfCancellation()),
        throwsA(anything),
      );
      expect(bytes, sourceSnapshot);
      await _expectStorageContract(dir, repository);

      final good = WordPdfPublisher(
        files: files,
        repository: repository,
        persistMetadata: () async {},
      );
      final published = await good.save(
        bytes,
        'Retry.pdf',
        WordPdfCancellation(),
      );
      expect(published.name, 'Retry.pdf');
      expect(published.location, isA<SandboxLocation>());
      expect(
        (published.location as SandboxLocation).path,
        path.join(dir.path, 'Retry.pdf'),
      );
      expect(await files.read(published), bytes);
      final registered = await repository.findById(published.id);
      expect(registered?.name, 'Retry.pdf');
      expect(registered?.location, isA<SandboxLocation>());
      expect(
        (registered!.location as SandboxLocation).path,
        path.join(dir.path, 'Retry.pdf'),
      );
      await _expectStorageContract(
        dir,
        repository,
        expectedFiles: {
          documentAppStorageLockName: 0,
          published.name: bytes.length,
        },
        expectedRepositoryIds: {published.id},
      );
    },
  );
  test(
    'cancel during metadata commit removes the new file and registration',
    () async {
      final dir = await Directory.systemTemp.createTemp('word-pdf-cancel-');
      addTearDown(() => dir.delete(recursive: true));
      final files = SandboxFileService(root: dir);
      final repository = _Repository();
      final cancel = WordPdfCancellation();
      final bytes = await testPdf('Cancelled');
      final sourceSnapshot = Uint8List.fromList(bytes);
      final store = WordPdfPublisher(
        files: files,
        repository: repository,
        persistMetadata: () async {
          cancel.cancel();
        },
      );
      await expectLater(
        store.save(bytes, 'Cancelled.pdf', cancel),
        throwsA(isA<WordPdfCancelled>()),
      );
      expect(bytes, sourceSnapshot);
      await _expectStorageContract(dir, repository);
    },
  );

  test(
    'rollback cleanup assertion rejects orphaned storage artifacts',
    () async {
      final fixtures = await Directory.systemTemp.createTemp(
        'word-pdf-ra04-negative-controls-',
      );
      addTearDown(() => fixtures.delete(recursive: true));

      final controls = <String, Future<void> Function(Directory, _Repository)>{
        'output PDF': (directory, _) => File(
          path.join(directory.path, 'orphan.pdf'),
        ).writeAsBytes([1, 2, 3]),
        'staging .tmp': (directory, _) =>
            File(path.join(directory.path, 'unowned.tmp')).writeAsBytes([4]),
        'backup .bak': (directory, _) =>
            File(path.join(directory.path, 'unowned.bak')).writeAsBytes([5]),
        'recovery file': (directory, _) => File(
          path.join(directory.path, 'unowned.recovery'),
        ).writeAsBytes([6]),
        'unfinished transaction directory': (directory, _) async {
          final operation = Directory(
            path.join(
              directory.path,
              '.documentapp-storage-v1',
              'operations',
              'fixture-operation',
            ),
          );
          await operation.create(recursive: true);
          await File(path.join(operation.path, 'payload')).writeAsBytes([7]);
        },
        'orphan repository row': (directory, repository) async {
          await repository.save(
            FileItem(
              id: 'orphan-row',
              name: 'orphan.pdf',
              type: DocumentFileType.pdf,
              location: SandboxLocation(
                path.join(directory.path, 'orphan.pdf'),
              ),
              sizeBytes: 3,
              modifiedAt: DateTime.utc(2026),
            ),
          );
        },
        'arbitrary file': (directory, _) =>
            File(path.join(directory.path, 'unexpected.bin')).writeAsBytes([8]),
        'coordination lock with wrong type': (directory, _) async {
          await File(
            path.join(directory.path, documentAppStorageLockName),
          ).delete();
          await Directory(
            path.join(directory.path, documentAppStorageLockName),
          ).create();
        },
      };

      for (final control in controls.entries) {
        final directory = Directory(path.join(fixtures.path, control.key));
        await directory.create();
        await File(
          path.join(directory.path, documentAppStorageLockName),
        ).create();
        final repository = _Repository();
        await control.value(directory, repository);

        await expectLater(
          _expectStorageContract(directory, repository),
          throwsA(isA<TestFailure>()),
          reason: 'The cleanup assertion must reject ${control.key}.',
        );
      }
    },
  );
}

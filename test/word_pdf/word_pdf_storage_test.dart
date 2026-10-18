import 'dart:io';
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
      final corrupt = WordPdfPublisher(
        files: _CorruptFiles(files),
        repository: repository,
        persistMetadata: () async {},
      );
      await expectLater(
        corrupt.save(bytes, 'Bad.pdf', WordPdfCancellation()),
        throwsA(anything),
      );
      expect(await repository.list(), isEmpty);
      expect(await dir.list().toList(), isEmpty);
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
      expect(await repository.list(), isEmpty);
      expect(await dir.list().toList(), isEmpty);
      final good = WordPdfPublisher(
        files: files,
        repository: repository,
        persistMetadata: () async {},
      );
      expect(
        (await good.save(bytes, 'Retry.pdf', WordPdfCancellation())).name,
        'Retry.pdf',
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
      final store = WordPdfPublisher(
        files: files,
        repository: repository,
        persistMetadata: () async {
          cancel.cancel();
        },
      );
      await expectLater(
        store.save(await testPdf('Cancelled'), 'Cancelled.pdf', cancel),
        throwsA(isA<WordPdfCancelled>()),
      );
      expect(await repository.list(), isEmpty);
      expect(await dir.list().toList(), isEmpty);
    },
  );
}

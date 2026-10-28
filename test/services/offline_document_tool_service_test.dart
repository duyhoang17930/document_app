import 'dart:io';
import 'dart:typed_data';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/services/offline_document_tool_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_document/pdf_document.dart' as pdf_doc;

Future<Uint8List> _fixture({
  required String text,
  required pdf.PdfPageFormat pageFormat,
  int pages = 1,
}) async {
  final document = pw.Document(compress: false);
  for (var index = 0; index < pages; index++) {
    document.addPage(
      pw.Page(
        pageFormat: pageFormat,
        build: (context) => pw.Center(child: pw.Text('$text-${index + 1}')),
      ),
    );
  }
  return document.save();
}

void main() {
  const service = OfflineDocumentToolService();

  test(
    'file based tool reads reject paths outside their configured sandbox',
    () async {
      final root = await Directory.systemTemp.createTemp('tool-file-boundary-');
      final parent = root.parent;
      addTearDown(() => root.delete(recursive: true));
      final sandbox = Directory('${root.path}${Platform.pathSeparator}sandbox');
      await sandbox.create();
      final outside = File(
        '${parent.path}${Platform.pathSeparator}outside.pdf',
      );
      final original = <int>[1, 2, 3, 4];
      await outside.writeAsBytes(original);
      addTearDown(() async {
        if (await outside.exists()) await outside.delete();
      });

      final files = SandboxFileService(root: sandbox);
      final tools = OfflineDocumentToolService(fileService: files);
      final escaped = FileItem(
        id: 'outside',
        name: 'outside.pdf',
        type: DocumentFileType.pdf,
        location: SandboxLocation(outside.path),
        sizeBytes: original.length,
        modifiedAt: DateTime.now(),
      );

      await expectLater(
        tools.readBytes(escaped),
        throwsA(isA<PermissionFailure>()),
      );
      expect(await outside.readAsBytes(), original);
    },
  );

  test('merges PDFs in requested order and preserves page sizes', () async {
    final first = await _fixture(
      text: 'FIRST',
      pageFormat: pdf.PdfPageFormat.a4,
      pages: 2,
    );
    final second = await _fixture(
      text: 'SECOND',
      pageFormat: pdf.PdfPageFormat.letter.landscape,
    );

    final output = await service.mergePdfBytes([second, first]);
    final document = pdf_doc.PdfDocument.open(output);

    expect(document.pageCount, 3);
    expect(
      document.page(0).mediaBox.width,
      closeTo(pdf.PdfPageFormat.letter.landscape.width, 0.1),
    );
    expect(
      document.page(0).mediaBox.height,
      closeTo(pdf.PdfPageFormat.letter.landscape.height, 0.1),
    );
    expect(
      document.page(1).mediaBox.width,
      closeTo(pdf.PdfPageFormat.a4.width, 0.1),
    );
    expect(
      document.page(2).mediaBox.height,
      closeTo(pdf.PdfPageFormat.a4.height, 0.1),
    );
  });

  test('splits an inclusive range and every page into valid PDFs', () async {
    final input = await _fixture(
      text: 'PAGE',
      pageFormat: pdf.PdfPageFormat.a4,
      pages: 3,
    );

    final range = await service.splitPdfBytes(input, startPage: 2, endPage: 3);
    expect(range, hasLength(1));
    expect(pdf_doc.PdfDocument.open(range.single).pageCount, 2);

    final pages = await service.splitPdfBytes(input);
    expect(pages, hasLength(3));
    for (final page in pages) {
      expect(pdf_doc.PdfDocument.open(page).pageCount, 1);
    }
  });

  test(
    'rejects invalid ranges and corrupted inputs without partial output',
    () async {
      final input = await _fixture(
        text: 'PAGE',
        pageFormat: pdf.PdfPageFormat.a4,
        pages: 2,
      );

      expect(
        () => service.splitPdfBytes(input, startPage: 0, endPage: 2),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => service.mergePdfBytes([
          Uint8List.fromList(<int>[1, 2, 3]),
          input,
        ]),
        throwsA(isA<PdfToolFailure>()),
      );
    },
  );

  test('locks with AES-256, rejects wrong passwords, and unlocks', () async {
    final input = await _fixture(
      text: 'CONFIDENTIAL',
      pageFormat: pdf.PdfPageFormat.a4,
    );

    final locked = await service.lockPdfBytes(
      input,
      userPassword: 'user-secret',
      ownerPassword: 'owner-secret',
      options: const PdfLockOptions(allowPrinting: false, allowCopying: false),
    );

    expect(() => pdf_doc.PdfDocument.open(locked), throwsA(isA<Exception>()));
    expect(
      () => pdf_doc.PdfDocument.open(locked, password: 'wrong-secret'),
      throwsA(isA<Exception>()),
    );
    expect(
      pdf_doc.PdfDocument.open(locked, password: 'user-secret').pageCount,
      1,
    );

    final unlocked = await service.unlockPdfBytes(
      locked,
      password: 'user-secret',
    );
    expect(pdf_doc.PdfDocument.open(unlocked).pageCount, 1);
  });

  test('does not disclose or accept an incorrect unlock password', () async {
    final input = await _fixture(
      text: 'CONFIDENTIAL',
      pageFormat: pdf.PdfPageFormat.a4,
    );
    final locked = await service.lockPdfBytes(
      input,
      userPassword: 'user-secret',
    );

    expect(
      () => service.unlockPdfBytes(locked, password: 'wrong-secret'),
      throwsA(
        isA<PdfToolFailure>().having(
          (error) => error.message,
          'message',
          isNot(contains('user-secret')),
        ),
      ),
    );
  });
}

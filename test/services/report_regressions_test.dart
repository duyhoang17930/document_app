import 'dart:io';
import 'package:xml/xml.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:document_app/src/services/offline_document_tool_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_document/pdf_document.dart' as pdf;

void main() {
  test(
    'file-based unlock and split authenticate before validating encrypted PDF',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'pdf-regression-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final service = OfflineDocumentToolService(
        fileService: SandboxFileService(root: directory),
      );
      final original = await const DefaultPdfExportService()
          .createBlankDocument(title: 'Locked');
      final bytes = await service.lockPdfBytes(
        original,
        userPassword: 'correct-password',
      );
      final file = File('${directory.path}/locked.pdf');
      await file.writeAsBytes(bytes);
      final item = FileItem(
        id: file.path,
        name: 'locked.pdf',
        type: DocumentFileType.pdf,
        location: SandboxLocation(file.path),
        sizeBytes: bytes.length,
        modifiedAt: DateTime.now(),
      );
      final unlocked = await service.unlockPdf(
        item,
        password: 'correct-password',
      );
      expect(pdf.PdfDocument.open(unlocked).pageCount, 1);
      final split = await service.splitPdf(item, password: 'correct-password');
      expect(pdf.PdfDocument.open(split.single).pageCount, 1);
      await expectLater(
        service.unlockPdf(item, password: 'wrong'),
        throwsA(isA<Exception>()),
      );
      expect(await file.readAsBytes(), bytes);
    },
  );

  test('blank spreadsheet contains no budget data', () {
    final document = SpreadsheetDocument(
      OoxmlPackage.open(LocalDocumentFactory.xlsx()),
    );
    expect(document.sheets, hasLength(1));
    expect(document.readCell('A1').value, isNull);
    expect(document.readCell('B3').value, isNull);
    final xml = document.package.readXml(document.sheetPart);
    expect(xml.findAllElements('dimension').single.getAttribute('ref'), 'A1');
    expect(xml.findAllElements('autoFilter'), isEmpty);
    expect(xml.findAllElements('pane'), isEmpty);
    expect(
      document.package.readXml(document.sheetPart).findAllElements('c'),
      isEmpty,
    );
  });

  test(
    'cached spreadsheet reads follow edits, external patches and undo restore',
    () {
      final document = SpreadsheetDocument(
        OoxmlPackage.open(LocalDocumentFactory.xlsx()),
      );
      expect(document.readCell('A1').value, isNull);
      final before = document.snapshot();
      document.setText('A1', 'Changed');
      document.setCellStyle('A1', const SpreadsheetCellStyle(bold: true));
      expect(document.readCell('A1').value, 'Changed');
      expect(document.styleFor('A1').bold, isTrue);
      document.package.patchXml(document.sheetPart, (xml) {
        xml.findAllElements('t').first.innerText = 'External edit';
      });
      expect(document.readCell('A1').value, 'External edit');
      document.restore(before);
      expect(document.readCell('A1').value, isNull);
      expect(document.styleFor('A1').bold, isFalse);
    },
  );

  test(
    'concurrent startup seeds once and deleted samples stay deleted after restart',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'library-regression-',
      );
      final database = DocumentAppDatabase.memory();
      addTearDown(() async {
        await database.close();
        await directory.delete(recursive: true);
      });
      final library = LocalDocumentLibrary.forDirectory(
        directory: directory,
        database: database,
      );
      await Future.wait([
        library.initialize(),
        library.initialize(),
        library.initialize(),
      ]);
      final samples = await library.repository.list();
      expect(samples, hasLength(4));
      for (final sample in samples) {
        await library.fileService!.delete(sample);
        await library.repository.delete(sample.id);
      }
      final restarted = LocalDocumentLibrary.forDirectory(
        directory: directory,
        database: database,
      );
      await restarted.initialize();
      expect(await restarted.repository.list(), isEmpty);
      // Upgrade case: tombstones also prevent reseeding when no marker exists.
      await File('${directory.path}/documents/.welcome-initialized').delete();
      await LocalDocumentLibrary.forDirectory(
        directory: directory,
        database: database,
      ).initialize();
      expect(await restarted.repository.list(), isEmpty);
    },
  );

  test(
    'tool history is persisted in recency order without duplicates',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'history-regression-',
      );
      final database = DocumentAppDatabase.memory();
      addTearDown(() async {
        await database.close();
        await directory.delete(recursive: true);
      });
      final library = LocalDocumentLibrary.forDirectory(
        directory: directory,
        database: database,
      );
      for (final tool in ['split', 'merge', 'lock', 'unlock', 'split']) {
        await library.recordToolUse(tool);
      }
      final restarted = LocalDocumentLibrary.forDirectory(
        directory: directory,
        database: database,
      );
      expect((await restarted.recentTools()).take(4), [
        'split',
        'unlock',
        'lock',
        'merge',
      ]);
    },
  );
}

import 'dart:typed_data';
import 'dart:io';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:document_app/src/services/tool_output_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_document/pdf_document.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'native sandbox import, edit, save, reopen and output preserve originals',
    (t) async {
      await t.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('Document journeys'))),
      );
      final root = await Directory.systemTemp.createTemp('document-journeys-');
      final library = LocalDocumentLibrary(root: root);
      try {
        final files = (await library.initialize())!;
        final initialCount = (await library.repository.list()).length;
        final original = LocalDocumentFactory.docx(text: 'Original');
        final word = await files.importBytes(
          bytes: original,
          name: 'original.docx',
        );
        await library.repository.save(word);
        final copy = await files.importBytes(
          bytes: await files.read(word),
          name: 'copy.docx',
        );
        await library.repository.save(copy);
        final wordPath = (copy.location as SandboxLocation).path;
        final wordModel = await const DocxEngine().open(Uri.file(wordPath));
        wordModel.replacePlainText('Edited copy');
        await const DocxEngine().save(wordModel, Uri.file(wordPath));
        expect(
          (await const DocxEngine().open(Uri.file(wordPath))).plainText,
          'Edited copy',
        );
        expect(await files.read(word), original);
        final sheet = await files.importBytes(
          bytes: LocalDocumentFactory.xlsx(),
          name: 'budget.xlsx',
        );
        await library.repository.save(sheet);
        final sheetUri = Uri.file((sheet.location as SandboxLocation).path);
        final workbook = await const XlsxEngine().open(sheetUri);
        workbook.setText('A1', '7');
        workbook.setFormula('B1', '=A1*2');
        await const XlsxEngine().save(workbook, sheetUri);
        expect(
          (await const XlsxEngine().open(sheetUri)).readCell('B1').value,
          '14',
        );
        final slide = await files.importBytes(
          bytes: LocalDocumentFactory.pptx(),
          name: 'deck.pptx',
        );
        await library.repository.save(slide);
        final slideUri = Uri.file((slide.location as SandboxLocation).path);
        final deck = await const PptxEngine().open(slideUri);
        final part = deck.addSlide(deck.slidePartNames.first);
        deck.insertShape(part, 'Diamond');
        await const PptxEngine().save(deck, slideUri);
        expect(
          (await const PptxEngine().open(slideUri)).shapes(part).last.preset,
          'diamond',
        );
        final pdf = pw.Document()
          ..addPage(pw.Page(build: (_) => pw.Text('Original PDF')));
        final source = PdfSource('fixture.pdf', await pdf.save());
        source.adapter.addFreeText('Annotation');
        final output =
            await LocalToolOutputStore(
              fileService: files,
              repository: library.repository,
              persistMetadata: library.persistMetadata,
            ).save([
              ToolOutputPart(
                name: 'output.pdf',
                type: DocumentFileType.pdf,
                bytes: source.bytes,
              ),
            ]);
        expect(
          PdfDocument.open(
            Uint8List.fromList(await files.read(output.single)),
          ).page(0).annotations,
          hasLength(1),
        );
        source.dispose();
        expect(await library.repository.list(), hasLength(initialCount + 5));
      } finally {
        await library.database.close();
        await root.delete(recursive: true);
      }
    },
  );
}

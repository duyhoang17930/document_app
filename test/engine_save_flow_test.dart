import 'dart:io';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:document_app/src/services/document_template_library.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'stale XLSX and PPTX editor snapshots cannot recreate renamed sources',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'office-rename-save-race-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final files = SandboxFileService(root: directory);

      final xlsxBytes = LocalDocumentFactory.xlsx();
      final xlsxItem = await files.importBytes(
        bytes: xlsxBytes,
        name: 'budget.xlsx',
      );
      final xlsxLocation = (xlsxItem.location as SandboxLocation).path;
      final xlsxModel = await const XlsxEngine().open(Uri.file(xlsxLocation));
      xlsxModel.setText('A1', 'Edited while open');
      final renamedXlsx = await files.rename(xlsxItem, 'budget-renamed.xlsx');
      await expectLater(
        files.withExistingFile(
          xlsxItem,
          (_) => const XlsxEngine().save(xlsxModel, Uri.file(xlsxLocation)),
        ),
        throwsA(isA<NotFoundFailure>()),
      );
      expect(await files.read(renamedXlsx), xlsxBytes);
      expect(await File(xlsxLocation).exists(), isFalse);

      final pptxBytes = LocalDocumentFactory.pptx(text: 'Original');
      final pptxItem = await files.importBytes(
        bytes: pptxBytes,
        name: 'slides.pptx',
      );
      final pptxLocation = (pptxItem.location as SandboxLocation).path;
      final pptxModel = await const PptxEngine().open(Uri.file(pptxLocation));
      final renamedPptx = await files.rename(pptxItem, 'slides-renamed.pptx');
      await expectLater(
        files.withExistingFile(
          pptxItem,
          (_) => const PptxEngine().save(pptxModel, Uri.file(pptxLocation)),
        ),
        throwsA(isA<NotFoundFailure>()),
      );
      expect(await files.read(renamedPptx), pptxBytes);
      expect(await File(pptxLocation).exists(), isFalse);
    },
  );

  test(
    'Excel edit undo redo save and reopen leaves source fixture untouched',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'xlsx-save-flow-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final source = File('${directory.path}/source.xlsx');
      final original = LocalDocumentFactory.xlsx();
      await source.writeAsBytes(original);
      final document = await const XlsxEngine().open(source.uri);
      final before = document.snapshot();
      document.setText('A1', 'Edited');
      document.mergeCells('A1:B1');
      final after = document.snapshot();
      final history = CommandHistory()
        ..execute(
          CallbackEditCommand(
            onApply: () => document.restore(after),
            onUndo: () => document.restore(before),
          ),
        );
      history.undo();
      expect(document.readCell('A1').value, isNot('Edited'));
      history.redo();
      final output = File('${directory.path}/output.xlsx');
      await const XlsxEngine().save(document, output.uri);
      expect(
        (await const XlsxEngine().open(output.uri)).readCell('A1').value,
        'Edited',
      );
      expect(await source.readAsBytes(), original);
    },
  );
  test('PowerPoint shape and slide edit undo redo save and reopen', () async {
    final directory = await Directory.systemTemp.createTemp('pptx-save-flow-');
    addTearDown(() => directory.delete(recursive: true));
    final source = File('${directory.path}/source.pptx');
    final original = LocalDocumentFactory.pptx(text: 'Original');
    await source.writeAsBytes(original);
    final document = await const PptxEngine().open(source.uri);
    final before = document.snapshot();
    final second = document.duplicateSlide(document.slidePartNames.first);
    document.insertShape(second, 'Diamond');
    document.replaceSlideText(second, 'Object text');
    final after = document.snapshot();
    final history = CommandHistory()
      ..execute(
        CallbackEditCommand(
          onApply: () => document.restore(after),
          onUndo: () => document.restore(before),
        ),
      );
    history.undo();
    expect(document.slidePartNames, hasLength(1));
    history.redo();
    final output = File('${directory.path}/output.pptx');
    await const PptxEngine().save(document, output.uri);
    final reopened = await const PptxEngine().open(output.uri);
    expect(reopened.slidePartNames, hasLength(2));
    expect(reopened.readSlideText(second), contains('Object text'));
    expect(reopened.shapes(second).last.preset, 'diamond');
    expect(await source.readAsBytes(), original);
  });
}

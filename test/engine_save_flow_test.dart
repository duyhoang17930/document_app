import 'dart:io';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:document_app/src/services/document_template_library.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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

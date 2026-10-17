import 'package:xml/xml.dart';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:document_app/src/services/document_template_library.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

SpreadsheetDocument workbook() =>
    SpreadsheetDocument(OoxmlPackage.open(LocalDocumentFactory.xlsx()));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'sheet switching commits to the original sheet and saved bytes include latest draft',
    () {
      final model = workbook();
      final first = model.sheetPart;
      final second = model.addSheet(name: 'Other');
      final history = CommandHistory();
      final session = SpreadsheetEditingSession(
        model,
        onEdit: history.recordApplied,
      );
      addTearDown(session.dispose);
      session.selectSheet(first);
      session.controller.text = '12';
      session.selectSheet(second);
      expect(model.readCell('A1').value, isNull);
      model.setFormula('B1', "='${model.sheets.first.name}'!A1*2");
      expect(model.readCell('B1').value, '24');
      session.selectSheet(first);
      session.controller.text = '50';
      session
          .commit(); // Save and Export flush synchronously before serialization.
      final reopened = SpreadsheetDocument(OoxmlPackage.open(model.snapshot()));
      expect(reopened.readCell('A1').value, '50');
      reopened.selectSheet(second);
      expect(reopened.readCell('B1').value, '100');
      history.undo();
      model.selectSheet(second);
      expect(model.readCell('B1').value, '24');
    },
  );

  test(
    'typing preserves composing without workbook mutations; commit is one undo',
    () {
      final model = workbook()..setText('A1', '100');
      final history = CommandHistory();
      final session = SpreadsheetEditingSession(
        model,
        onEdit: history.recordApplied,
      );
      addTearDown(session.dispose);
      final revision = model.package.revision;
      final layout = model.layoutRevision;
      for (final text in ['1', '12', '125', '125000']) {
        final value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
          composing: TextRange(start: 0, end: text.length),
        );
        session.controller.value = value;
        expect(session.controller.value, value);
        expect(model.package.revision, revision);
        expect(history.canUndo, isFalse);
        expect(model.readCell('A1').value, '100');
      }
      expect(session.hasDraftChanges, isTrue);
      session.commit();
      expect(model.readCell('A1').value, '125000');
      expect(model.layoutRevision, layout);
      expect(history.undo(), isTrue);
      expect(model.readCell('A1').value, '100');
      expect(history.canUndo, isFalse);
      expect(history.isModified, isFalse);
      expect(history.redo(), isTrue);
      expect(model.readCell('A1').value, '125000');
    },
  );

  test(
    'cell undo preserves formula/style and removes newly inserted cells',
    () {
      final model = workbook()..setFormula('B7', '=1+2');
      model.setCellStyle(
        'B7',
        const SpreadsheetCellStyle(bold: true, numberFormat: 'currency'),
      );
      final before = model.readCell('B7');
      final edit = model.editCell('B7', '125000')!;
      edit.undo();
      expect(model.readCell('B7').formula, before.formula);
      expect(model.readCell('B7').styleIndex, before.styleIndex);
      expect(model.readCell('B7').value, '3');
      edit.apply();
      expect(model.readCell('B7').value, '125000');
      final inserted = model.editCell('Z999', 'new')!;
      inserted.undo();
      expect(model.readCell('Z999').value, isNull);
      expect(
        model.package
            .readXml(model.sheetPart)
            .findAllElements('row')
            .where((r) => r.getAttribute('r') == '999'),
        isEmpty,
      );
    },
  );

  test(
    'dependency chains and boolean caches stay correct through edits and undo',
    () {
      final model = workbook()..setText('A1', '10');
      model.setFormula('B1', '=A1*2');
      model.setFormula('C1', '=B1+5');
      model.setFormula('D1', '=100+1');
      final edit = model.editCell('A1', '20')!;
      expect(model.readCell('C1').value, '45');
      expect(model.lastRecalculatedCells, {
        '${model.sheetPart}!B1',
        '${model.sheetPart}!C1',
      });
      edit.undo();
      expect(model.readCell('C1').value, '25');
      model.setFormula('E1', '=FALSE');
      model.setFormula('F1', '=IF(E1,1,2)');
      expect(model.readCell('F1').value, '2');
      model.setFormula('G1', '=IF(E1,A1,7)');
      model.setText('A1', '30');
      expect(model.readCell('G1').value, '7');
      model.setFormula('B1', '=D1*2');
      model.setText('A1', '40');
      expect(model.readCell('C1').value, '207');
      expect(
        model.lastRecalculatedCells.contains('${model.sheetPart}!B1'),
        isFalse,
      );
    },
  );

  test(
    'part edits undo ranges together, rollback exceptions and invalidate layout',
    () {
      final model = workbook();
      final initialLayout = model.layoutRevision;
      final edit = model.edit(() {
        model.setText('A1', 'one');
        model.setText('B1', 'two');
        model.setRowHeight(1, 60);
      })!;
      expect(model.layoutRevision, greaterThan(initialLayout));
      edit.undo();
      expect(model.readCell('B1').value, isNull);
      edit.apply();
      expect(model.readCell('A1').value, 'one');
      expect(model.readCell('B1').value, 'two');
      expect(
        () => model.edit(() {
          model.setText('B1', 'bad');
          throw StateError('rollback');
        }),
        throwsStateError,
      );
      expect(model.readCell('B1').value, 'two');
    },
  );

  test(
    'selection commits, cancel discards, and recovery contains only a copy of draft',
    () async {
      final model = workbook();
      final history = CommandHistory();
      final session = SpreadsheetEditingSession(
        model,
        onEdit: history.recordApplied,
      );
      addTearDown(session.dispose);
      session.controller.text = 'first';
      session.select('B1');
      expect(model.readCell('A1').value, 'first');
      session.controller.text = 'draft';
      final revision = model.package.revision;
      final recovered = SpreadsheetDocument(
        OoxmlPackage.open(await session.recoveryBytes()),
      );
      expect(recovered.readCell('B1').value, 'draft');
      expect(model.readCell('B1').value, isNull);
      expect(model.package.revision, revision);
      session.cancel();
      expect(session.hasDraftChanges, isFalse);
      expect(history.undo(), isTrue);
      expect(history.canUndo, isFalse);
    },
  );
}

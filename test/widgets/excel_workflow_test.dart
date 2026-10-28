import 'dart:io';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/screens/non_word_document_editor_page.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:document_app/src/services/document_template_library.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mixed range becomes uniform and survives undo snapshot and reopen', () {
    final doc = SpreadsheetDocument(
      OoxmlPackage.open(LocalDocumentFactory.xlsx()),
    );
    doc.setText('A1', '2');
    doc.setFormula('B1', '=A1*3');
    doc.setCellStyle('A1', const SpreadsheetCellStyle(bold: true));
    final before = doc.snapshot();
    expect(doc.stylesInRange('A1:B1').map((s) => s.bold).toSet(), {
      true,
      false,
    });
    doc.toggleRangeStyle('A1:B1', 'Bold');
    expect(doc.stylesInRange('A1:B1').every((s) => s.bold), isTrue);
    doc.toggleRangeStyle('A1:B1', 'Wrap');
    doc.toggleRangeStyle('A1:B1', 'Wrap');
    expect(doc.stylesInRange('A1:B1').every((s) => !s.wrapText), isTrue);
    doc.setColumnWidth('A', 100);
    expect(doc.columnWidthUnits('A'), 100); // Unclamped dialog value.
    final reopened = SpreadsheetDocument(OoxmlPackage.open(doc.snapshot()));
    expect(reopened.styleFor('B1').bold, isTrue);
    expect(reopened.readCell('B1').value, '6');
    doc.restore(before);
    expect(doc.stylesInRange('A1:B1').map((s) => s.bold).toSet(), {
      true,
      false,
    });
    expect(doc.stylesInRange('A1:XFD1048576').map((s) => s.bold).toSet(), {
      true,
      false,
    });
  });
  testWidgets('editor range updates mixed state and undo restores it', (
    t,
  ) async {
    late Directory root;
    late File file;
    final doc = SpreadsheetDocument(
      OoxmlPackage.open(LocalDocumentFactory.xlsx()),
    );
    doc.setCellStyle('A1', const SpreadsheetCellStyle(bold: true));
    await t.runAsync(() async {
      root = await Directory.systemTemp.createTemp('excel-workflow-');
      file = File('${root.path}/workbook.xlsx');
      await file.writeAsBytes(doc.snapshot());
    });
    final item = FileItem(
      id: 'workflow',
      name: 'workbook.xlsx',
      type: DocumentFileType.xlsx,
      location: SandboxLocation(file.path),
      sizeBytes: 0,
      modifiedAt: DateTime(2026),
    );
    await t.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: NonWordDocumentEditorPage(
          item: item,
          fileService: SandboxFileService(root: root),
          initialMode: 'Edit',
        ),
      ),
    );
    await t.runAsync(() async {
      for (
        var i = 0;
        i < 1500 && find.byType(SpreadsheetGrid).evaluate().isEmpty;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await t.pump();
      }
    });
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Select range'));
    await t.pumpAndSettle();
    await t.enterText(
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.byType(TextField),
      ),
      'A1:B1',
    );
    await t.tap(find.text('Select'));
    await t.pumpAndSettle();
    EditorActionView bold() => t
        .widgetList<EditorActionButton>(find.byType(EditorActionButton))
        .firstWhere((w) => w.action.id == 'bold')
        .action;
    expect(bold().mixed, isTrue);
    bold().onPressed!();
    await t.pumpAndSettle();
    expect(bold().selected, isTrue);
    expect(bold().mixed, isFalse);
    await t.tap(find.byKey(const ValueKey('editor-undo')));
    await t.pumpAndSettle();
    expect(bold().mixed, isTrue);
    final size = t
        .widgetList<EditorActionButton>(find.byType(EditorActionButton))
        .firstWhere((w) => w.action.id == 'fontSize');
    size.action.onPressed!();
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    await t.enterText(
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.byType(TextField),
      ),
      '0',
    );
    await t.tap(find.text('Apply'));
    await t.pump();
    expect(find.byType(AppDialog), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(bold().mixed, isTrue);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(() async {
      await root.delete(recursive: true);
    });
  });
  testWidgets(
    'numeric control keeps invalid input recoverable and cancel returns null',
    (t) async {
      double? result;
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showEditorNumberDialog(
                  context,
                  title: 'Font size',
                  initialValue: 11,
                  min: 1,
                  max: 409,
                  errorLabel: 'Enter 1 to 409',
                  cancelLabel: 'Cancel',
                  applyLabel: 'Apply',
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      expect(
        t.widget<TextField>(find.byType(TextField)).controller!.text,
        '11.0',
      );
      for (final input in ['NaN', 'Infinity', '0', '410']) {
        await t.enterText(find.byType(TextField), input);
        await t.tap(find.text('Apply'));
        await t.pump();
        expect(find.text('Enter 1 to 409'), findsOneWidget);
      }
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(result, isNull);
      expect(t.takeException(), isNull);
    },
  );
}

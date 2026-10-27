import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/services/document_template_library.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app(Widget child) => MaterialApp(
  locale: const Locale('vi'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  testWidgets('SUM shortcut requests arguments and cancel preserves workbook', (
    tester,
  ) async {
    final model = SpreadsheetDocument(
      OoxmlPackage.open(LocalDocumentFactory.xlsx()),
    );
    model.setText('B2', '3');
    model.setText('B3', '4');
    await tester.pumpWidget(app(SpreadsheetGrid(document: model)));
    await tester.pumpAndSettle();
    final revision = model.package.revision;
    await tester.tap(find.byTooltip('Insert SUM formula'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(model.package.revision, revision);
    await tester.tap(find.byTooltip('Insert SUM formula'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'B2:B3');
    await tester.tap(find.text('Insert'));
    await tester.pumpAndSettle();
    expect(model.readCell('A1').value, '7');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'grid shares one controller, preserves composition and bounds editors after scrolling',
    (tester) async {
      final model = SpreadsheetDocument(
        OoxmlPackage.open(LocalDocumentFactory.xlsx()),
      );
      final session = SpreadsheetEditingSession(model);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        app(SpreadsheetGrid(document: model, session: session)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      final revision = model.package.revision;
      await tester.tap(find.byType(TextField).first);
      await tester.pump();
      const composing = TextEditingValue(
        text: '\u0111ang',
        selection: TextSelection.collapsed(offset: 4),
        composing: TextRange(start: 0, end: 4),
      );
      tester.testTextInput.updateEditingValue(composing);
      await tester.pump();
      expect(session.controller.value, composing);
      expect(model.package.revision, revision);
      final fields = tester
          .widgetList<TextField>(find.byType(TextField))
          .toList();
      expect(fields, hasLength(2));
      expect(fields.map((field) => field.controller).toSet(), {
        session.controller,
      });
      await tester.tap(find.byKey(const ValueKey('edit-A1')));
      await tester.pump();
      expect(model.package.revision, revision);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(model.readCell('A1').value, '\u0111ang');
      expect(find.byType(TextField), findsOneWidget);
      await tester.drag(find.byType(SpreadsheetGrid), const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'slide text refreshes after snapshot restore at narrow large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 850);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final model = PresentationDocument(
        OoxmlPackage.open(LocalDocumentFactory.pptx(text: 'Before')),
      );
      final before = model.snapshot();
      await tester.pumpWidget(app(SlideCanvas(document: model)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Before').first);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('Before').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Changed');
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(model.editableText(model.slidePartNames.first), 'Changed');
      model.restore(before);
      await tester.pumpWidget(app(SlideCanvas(document: model)));
      await tester.pumpAndSettle();
      expect(find.text('Before'), findsWidgets);
      expect(find.text('Changed'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('spreadsheet keeps formula input in a draft until Done', (
    tester,
  ) async {
    final model = SpreadsheetDocument(
      OoxmlPackage.open(LocalDocumentFactory.xlsx()),
    );
    await tester.pumpWidget(app(SpreadsheetGrid(document: model)));
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    try {
      expect(find.bySemanticsLabel('A1'), findsOneWidget);
    } finally {
      semantics.dispose();
    }
    await tester.enterText(find.byType(TextField).first, '=SUM(1,2)');
    await tester.pump();
    expect(model.readCell('A1').formula, isNull);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(model.readCell('A1').formula, 'SUM(1,2)');
    expect(tester.takeException(), isNull);
  });
}

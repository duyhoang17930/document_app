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
  testWidgets(
    'spreadsheet exposes selected cell semantics and live formula editing',
    (tester) async {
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
      expect(model.readCell('A1').formula, 'SUM(1,2)');
      expect(tester.takeException(), isNull);
    },
  );
}

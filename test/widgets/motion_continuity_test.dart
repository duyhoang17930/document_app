import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:document_app/src/editing/editor_action.dart';
import 'package:document_app/src/editing/editor_shell.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/services/document_template_library.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final reduced in [false, true]) {
    testWidgets('mode changes preserve grid draft with reduced=$reduced', (
      t,
    ) async {
      final document = SpreadsheetDocument(
        OoxmlPackage.open(LocalDocumentFactory.xlsx()),
      );
      var mode = EditorMode.edit;
      late StateSetter update;
      await t.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: StatefulBuilder(
              builder: (context, setState) {
                update = setState;
                return Scaffold(
                  body: Column(
                    children: [
                      EditorRibbon(
                        kind: EditorKind.sheet,
                        mode: mode,
                        isEnabled: (_) => true,
                        onAction: (_) {},
                      ),
                      Expanded(
                        child: SpreadsheetGrid(
                          key: const ValueKey('canvas'),
                          document: document,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      );
      final gridState = t.state(find.byType(SpreadsheetGrid));
      final field = find.byType(TextField).first;
      await t.tap(field);
      await t.pump();
      await t.enterText(field, 'retained draft');
      for (final next in [
        EditorMode.insert,
        EditorMode.format,
        EditorMode.edit,
      ]) {
        update(() => mode = next);
        await t.pump(const Duration(milliseconds: 30));
      }
      await t.pumpAndSettle();
      expect(t.state(find.byType(SpreadsheetGrid)), same(gridState));
      expect(t.widget<TextField>(field).controller!.text, 'retained draft');
      final transition = find.descendant(
        of: find.byType(EditorChromeTransition),
        matching: find.byType(AnimatedSize),
      );
      if (reduced) {
        expect(transition, findsNothing);
      } else {
        expect(t.widget<AnimatedSize>(transition).duration, AppMotion.ribbon);
      }
      expect(t.takeException(), isNull);
    });
  }
}

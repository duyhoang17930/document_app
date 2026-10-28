import 'package:document_app/src/editing/editor_action.dart';
import 'package:document_app/src/editing/editor_shell.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/screens/pptx_ribbon.dart';
import 'package:document_app/src/screens/word_ribbon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final scale in [1.0, 1.5]) {
    testWidgets('Editor toolbars share height at text scale $scale', (
      tester,
    ) async {
      final ribbons = <Widget>[
        WordRibbon(
          children: [
            WordRibbonAction(
              label: 'Insert',
              asset: 'insert-image',
              onPressed: () {},
            ),
          ],
        ),
        for (final mode in [EditorMode.edit, EditorMode.insert])
          PptxRibbon(
            mode: mode,
            isEnabled: (_) => true,
            onAction: (_) {},
            onFormat: (_, _) {},
          ),
        for (final kind in [EditorKind.pdf, EditorKind.sheet])
          EditorRibbon(
            kind: kind,
            mode: EditorMode.insert,
            isEnabled: (_) => true,
            onAction: (_) {},
          ),
      ];
      double? expectedHeight;
      for (final ribbon in ribbons) {
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(400, 600),
                textScaler: TextScaler.linear(scale),
              ),
              child: Scaffold(body: Column(children: [ribbon])),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final height = tester.getSize(find.byWidget(ribbon)).height;
        expectedHeight ??= height;
        expect(height, expectedHeight);
        if (scale == 1) expect(height, 74);
        expect(tester.takeException(), isNull);
      }
    });
  }
}

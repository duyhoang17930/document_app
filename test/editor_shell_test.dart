import 'package:document_app/src/editing/editor_action.dart';
import 'package:document_app/src/editing/editor_shell.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 600.0]) {
    for (final kind in EditorKind.values) {
      testWidgets('$kind shell at $width supports mode and disabled actions', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var dispatched = false;
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              appBar: EditorHeader(
                kind: kind,
                mode: EditorMode.edit,
                modes: const [EditorMode.edit, EditorMode.insert],
                compact: width < 600,
                dirty: true,
                busy: false,
                onMode: (_) {},
                onBack: () {},
                onSave: () {},
                onUndo: null,
                onRedo: null,
                onShare: null,
                onMenu: () {},
              ),
              body: EditorRibbon(
                kind: kind,
                mode: EditorMode.edit,
                isEnabled: (_) => false,
                onAction: (_) => dispatched = true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final semantics = tester.ensureSemantics();
        try {
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        } finally {
          semantics.dispose();
        }
        expect(tester.takeException(), isNull);
        expect(dispatched, isFalse);
        expect(
          tester
              .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.undo))
              .onPressed,
          isNull,
        );
      });
    }
  }
}

import 'package:document_app/src/editing/editor_action.dart';
import 'package:document_app/src/editing/editor_shell.dart';
import 'package:document_app/design_system/src/widgets/editor/editor_mode_picker.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('busy editor blocks navigation and all header commands', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          appBar: EditorHeader(
            kind: EditorKind.pdf,
            mode: EditorMode.edit,
            modes: const [EditorMode.edit],
            compact: false,
            dirty: true,
            busy: true,
            onMode: (_) => calls++,
            onBack: () => calls++,
            onSave: () => calls++,
            onUndo: () => calls++,
            onRedo: () => calls++,
            onShare: () => calls++,
            onMenu: () => calls++,
          ),
        ),
      ),
    );
    for (final button in tester.widgetList<IconButton>(
      find.byType(IconButton),
    )) {
      expect(button.onPressed, isNull);
    }
    expect(
      tester
          .widget<EditorModePicker<EditorMode>>(
            find.byType(EditorModePicker<EditorMode>),
          )
          .onChanged,
      isNull,
    );
    expect(calls, 0);
  });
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
                disabledReason: (_) => 'Select an area on a page first.',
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
          find.byWidgetPredicate(
            (widget) =>
                widget is Tooltip &&
                widget.message!.contains('Select an area on a page first.'),
          ),
          findsWidgets,
        );
        expect(
          tester
              .widget<IconButton>(find.byKey(const ValueKey('editor-undo')))
              .onPressed,
          isNull,
        );
      });
    }
  }
}

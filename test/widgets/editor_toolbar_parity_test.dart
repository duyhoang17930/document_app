import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/src/editing/editor_action.dart';
import 'package:document_app/src/editing/editor_shell.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/screens/word_editor_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 390.0, 600.0, 1024.0]) {
    for (final scale in [1.0, 1.6, 2.0]) {
      for (final locale in ['en', 'vi']) {
        testWidgets('shared headers $width $scale $locale', (tester) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final bodies = <PreferredSizeWidget>[
            WordAppBar(
              mode: 'Edit',
              onBack: () {},
              canUndo: false,
              canRedo: false,
              onUndo: null,
              onRedo: null,
              onModeChanged: (_) {},
              onToggleFit: () {},
              onMore: () {},
              documentName: 'fixture.docx',
              hasUnsavedChanges: true,
              textScale: scale,
            ),
            for (final kind in EditorKind.values)
              EditorHeader(
                kind: kind,
                mode: EditorMode.edit,
                modes: const [EditorMode.edit, EditorMode.insert],
                onMode: (_) {},
                onBack: () {},
                onSave: () {},
                onUndo: null,
                onRedo: null,
                onShare: null,
                onMenu: () {},
                dirty: true,
                busy: false,
                compact: width < 600,
                documentName: 'fixture.${kind.name}',
                textScale: scale,
              ),
          ];
          for (final header in bodies) {
            await tester.pumpWidget(
              MaterialApp(
                theme: AppTheme.dark(),
                locale: Locale(locale),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                builder: (_, child) => MediaQuery(
                  data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: Scaffold(appBar: header, body: const Text('Canvas')),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final positions = ['done', 'undo', 'redo', 'more']
                .map(
                  (id) =>
                      tester.getCenter(find.byKey(ValueKey('editor-$id'))).dx,
                )
                .toList();
            expect(positions, orderedEquals([...positions]..sort()));
            if (header is WordAppBar) {
              expect(find.byType(WordAppBar), findsOneWidget);
            } else {
              expect(find.byType(EditorChromeHeader), findsOneWidget);
            }
            expect(find.textContaining('fixture.'), findsOneWidget);
            for (final id in ['done', 'undo', 'redo', 'more']) {
              final size = tester.getSize(find.byKey(ValueKey('editor-$id')));
              expect(size.width, greaterThanOrEqualTo(48));
              expect(size.height, greaterThanOrEqualTo(48));
            }
          }
        });
      }
    }
  }

  testWidgets('color validation keeps input open and cancel changes nothing', (
    tester,
  ) async {
    Color? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              chosen = await showEditorColorPicker(
                context,
                title: 'Color',
                cancelLabel: 'Cancel',
                applyLabel: 'Apply',
                invalidLabel: 'Invalid',
                current: Colors.blue,
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.colorize_rounded));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '#wrong');
    await tester.tap(find.text('Apply'));
    await tester.pump();
    expect(find.text('Invalid'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(chosen, isNull);
  });
}

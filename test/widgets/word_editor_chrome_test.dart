import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/screens/word_editor_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final locale in ['en', 'vi']) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'draw/review chrome has themed accessible controls $locale $scale',
        (t) async {
          t.view.physicalSize = const Size(320, 850);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.resetPhysicalSize);
          addTearDown(t.view.resetDevicePixelRatio);
          void action() {}
          final toolbars = [
            WordDrawToolbar(
              isDrawingEnabled: true,
              drawColor: Colors.blue,
              strokeWidth: 2,
              onToggleDraw: action,
              onColorTap: action,
              onThicknessTap: action,
              onClear: action,
              onInsert: action,
              onDelete: action,
            ),
            WordReviewToolbar(
              trackChanges: true,
              showChanges: false,
              onToggleTrackChanges: action,
              onToggleShowChanges: action,
              onAccept: action,
              onReject: action,
              onComment: action,
              onPrevious: action,
              onNext: action,
              onAuthor: action,
              onMarkupMode: (_) {},
              hasSelection: true,
              hasChanges: true,
              hasComments: true,
              onPreviousChange: action,
              onNextChange: action,
              onAcceptAll: action,
              onRejectAll: action,
            ),
          ];
          for (final toolbar in toolbars) {
            await t.pumpWidget(
              MaterialApp(
                theme: AppTheme.dark(),
                locale: Locale(locale),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                builder: (_, child) => MediaQuery(
                  data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: Scaffold(
                  body: Column(
                    children: [
                      toolbar,
                      const Expanded(child: Text('Canvas')),
                    ],
                  ),
                ),
              ),
            );
            await t.pumpAndSettle();
            final actions = t
                .widgetList<EditorActionButton>(find.byType(EditorActionButton))
                .toList();
            expect(actions.any((a) => a.action.selected), isTrue);
            for (final control in actions) {
              final key = find.byKey(
                ValueKey('editor-action-${control.action.id}'),
              );
              await t.ensureVisible(key);
              await t.pumpAndSettle();
              expect(t.getSize(key).height, greaterThanOrEqualTo(48));
              expect(t.getSize(key).width, greaterThanOrEqualTo(48));
            }
            if (toolbar is WordReviewToolbar) {
              final popup = find.byType(PopupMenuButton<String>);
              await t.ensureVisible(popup);
              await t.pumpAndSettle();
              expect(t.getSize(popup).height, greaterThanOrEqualTo(48));
              expect(t.getSize(popup).width, greaterThanOrEqualTo(48));
            }
            final semantics = t.ensureSemantics();
            await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
            semantics.dispose();
            expect(t.takeException(), isNull);
          }
          expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
          expect(find.byIcon(Icons.cancel_rounded), findsOneWidget);
        },
      );
    }
  }
}

import 'dart:io';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/src/screens/non_word_document_editor_page.dart';
import 'package:document_app/src/editing/editor_action.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/services/document_template_library.dart';
import 'package:document_app/src/widgets/presentation_shape_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'editor duplicate and undo reconcile slide before format gating',
    (t) async {
      late Directory root;
      late File file;
      await t.runAsync(() async {
        root = await Directory.systemTemp.createTemp('ppt-workflow-');
        file = File('${root.path}/deck.pptx');
        await file.writeAsBytes(LocalDocumentFactory.pptx());
      });
      final item = FileItem(
        id: 'deck',
        name: 'deck.pptx',
        type: DocumentFileType.pptx,
        location: SandboxLocation(file.path),
        sizeBytes: 0,
        modifiedAt: DateTime(2026),
      );
      await t.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: NonWordDocumentEditorPage(item: item, initialMode: 'Insert'),
        ),
      );
      await t.runAsync(() async {
        for (
          var i = 0;
          i < 1500 && find.byType(SlideCanvas).evaluate().isEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await t.pump();
        }
      });
      await t.pumpAndSettle();
      t
          .widgetList<EditorActionButton>(find.byType(EditorActionButton))
          .firstWhere((w) => w.action.id == 'duplicate')
          .action
          .onPressed!();
      await t.pumpAndSettle();
      final canvas = t.widget<SlideCanvas>(find.byType(SlideCanvas));
      expect(canvas.document.slidePartNames, hasLength(2));
      for (final mode in [EditorMode.format, EditorMode.edit]) {
        await t.tap(find.byType(PopupMenuButton<EditorMode>));
        await t.pumpAndSettle();
        await t.tap(
          find.text(mode == EditorMode.format ? 'Format' : 'Edit').last,
        );
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('editor-undo')));
        await t.pumpAndSettle();
        expect(canvas.document.slidePartNames, hasLength(1));
        expect(t.takeException(), isNull);
        await t.tap(find.byKey(const ValueKey('editor-redo')));
        await t.pumpAndSettle();
        expect(canvas.document.slidePartNames, hasLength(2));
      }
      await t.pumpWidget(const SizedBox());
      await t.runAsync(() async {
        await root.delete(recursive: true);
      });
    },
  );
  for (final language in ['en', 'vi']) {
    testWidgets(
      'shape picker fits narrow 2x $language and cancel preserves canvas',
      (t) async {
        t.view.physicalSize = const Size(320, 740);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        String? result;
        await t.pumpWidget(
          MaterialApp(
            locale: Locale(language),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    result = await showPresentationShapePicker(context);
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.text('Open'));
        await t.pumpAndSettle();
        await t.drag(find.byType(GridView), const Offset(0, -600));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        Navigator.of(t.element(find.byType(GridView))).pop();
        await t.pumpAndSettle();
        expect(result, isNull);
      },
    );
  }
  testWidgets(
    'canvas shape insertion follows selected slide and survives reopen',
    (t) async {
      final doc = PresentationDocument(
        OoxmlPackage.open(LocalDocumentFactory.pptx()),
      );
      final first = doc.slidePartNames.first;
      final second = doc.addSlide(first);
      final beforeFirst = doc.package.partBytes(first);
      await t.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SlideCanvas(document: doc, selectedSlide: second),
          ),
        ),
      );
      await t.tap(find.text('Insert shape'));
      await t.pumpAndSettle();
      await t.tap(find.text('Diamond'));
      await t.pumpAndSettle();
      expect(doc.shapes(second).last.preset, 'diamond');
      expect(doc.package.partBytes(first), beforeFirst);
      expect(doc.canOrderSelectedObject(second, 'Top'), isFalse);
      expect(doc.canOrderSelectedObject(second, 'Bottom'), isTrue);
      doc.orderSelectedObject(second, 'Bottom');
      expect(doc.canOrderSelectedObject(second, 'Bottom'), isFalse);
      doc.toggleTextStyle(second, 'Bold');
      doc.setSlideFormat(second, background: '#123456');
      final reopened = PresentationDocument(
        OoxmlPackage.open(doc.package.encode()),
      )..selectedObjectId = doc.selectedObjectId;
      expect(reopened.textStyleFor(second).bold, isTrue);
      expect(reopened.slideFormatFor(second).background, '#123456');
      expect(t.takeException(), isNull);
    },
  );
}

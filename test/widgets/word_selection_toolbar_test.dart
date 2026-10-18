import 'dart:io';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/screens/document_editor_page.dart';
import 'package:document_app/src/screens/word_editor_ui.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import '../support/word_test_helpers.dart';

import '../engine_docx/structured_document_test.dart' show fixture;

void main() {
  testWidgets(
    'toolbar font dropdown and colors preserve cell selection and undo/redo',
    (tester) async {
      late Directory directory;
      late File file;
      await tester.runAsync(() async {
        directory = await Directory.systemTemp.createTemp('word-selection-');
        file = File('${directory.path}/test.docx');
        final package = fixture().package;
        // The parser fixture is intentionally a partial ZIP. An editor-open
        // test must include the manifests required for a valid DOCX.
        final template = OoxmlPackage.open(LocalDocumentFactory.docx());
        for (final name in template.partNames) {
          if (name != 'word/document.xml') {
            package.addPart(name, template.partBytes(name));
          }
        }
        await file.writeAsBytes(package.encode());
      });
      final item = FileItem(
        id: file.path,
        name: 'test.docx',
        type: DocumentFileType.docx,
        location: SandboxLocation(file.path),
        sizeBytes: 0,
        modifiedAt: DateTime.now(),
      );
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Scaffold(
              body: TextButton(
                onPressed: () => context.push('/editor'),
                child: const Text('Open'),
              ),
            ),
          ),
          GoRoute(
            path: '/editor',
            builder: (_, _) => DocumentEditorPage(
              item: item,
              wordDraftStore: WordDraftStore(
                root: Directory('${directory.path}/private-drafts'),
              ),
            ),
          ),
        ],
      );
      addTearDown(() async {
        router.dispose();
        await directory.delete(recursive: true);
      });
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.tap(find.text('Open'));
      await waitForWordEditor(tester);
      final field = find.byType(TextField).at(3);
      await tester.tap(field);
      final controller = tester.widget<TextField>(field).controller!;
      controller.selection = const TextSelection(
        baseOffset: 2,
        extentOffset: 8,
      );
      await tester.pump();
      WordEditToolbar toolbar() =>
          tester.widget<WordEditToolbar>(find.byType(WordEditToolbar));
      final fontButton = find.byKey(const ValueKey('word-font-button'));
      final fontMenu = find.byKey(const ValueKey('word-font-menu'));
      final fontList = find.byKey(const ValueKey('word-font-list'));
      final buttonBounds = tester.getRect(fontButton);
      await tester.tap(fontButton);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(
        tester.getTopLeft(fontMenu).dy,
        closeTo(buttonBounds.bottom + 4, 1),
      );
      expect(tester.getTopLeft(fontMenu).dx, closeTo(buttonBounds.left, 1));
      await tester.drag(fontList, const Offset(0, -180));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('word-font-Courier New')).hitTestable(),
        findsOneWidget,
      );
      await tester.drag(fontList, const Offset(0, 180));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('word-font-Aptos')).hitTestable(),
        findsOneWidget,
      );
      await tester.tapAt(
        tester.getBottomRight(find.byType(Scaffold)).translate(-4, -4),
      );
      await tester.pumpAndSettle();
      expect(fontMenu, findsNothing);
      expect(
        controller.selection,
        const TextSelection(baseOffset: 2, extentOffset: 8),
      );
      await tester.tap(fontButton);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('word-font-Arial')));
      await tester.pumpAndSettle();
      expect(toolbar().selectedFont, 'Arial');
      expect(
        controller.selection,
        const TextSelection(baseOffset: 2, extentOffset: 8),
      );
      final toolbarBottom = tester
          .getBottomLeft(find.byType(WordEditToolbar))
          .dy;
      final palette = find.byKey(const ValueKey('word-color-palette'));
      toolbar().onFontColorTap();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(palette).dy, closeTo(toolbarBottom + 4, 1));
      expect(find.byType(BottomSheet), findsNothing);
      await tester.tapAt(
        tester.getBottomRight(find.byType(Scaffold)).translate(-4, -4),
      );
      await tester.pumpAndSettle();
      expect(palette, findsNothing);
      expect(
        controller.selection,
        const TextSelection(baseOffset: 2, extentOffset: 8),
      );
      toolbar().onFontColorTap();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('word-color-Đỏ')));
      await tester.pumpAndSettle();
      expect(
        controller.selection,
        const TextSelection(baseOffset: 2, extentOffset: 8),
      );
      expect(toolbar().fontColor, const Color(0xFFE53935));
      toolbar().onHighlightColorTap();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(palette).dy, closeTo(toolbarBottom + 4, 1));
      expect(find.byType(BottomSheet), findsNothing);
      await tester.tap(find.byKey(const ValueKey('word-color-Xanh lơ')));
      await tester.pumpAndSettle();
      expect(toolbar().highlightColor, const Color(0xFF00FFFF));
      final context = tester.element(field);
      final span = controller.buildTextSpan(
        context: context,
        withComposing: false,
      );
      final spans = span.children!.cast<TextSpan>();
      expect(
        spans
            .where((s) => s.style?.fontFamily == 'Arial')
            .map((s) => s.text)
            .join(),
        'rst it',
      );
      expect(
        spans
            .where((s) => s.style?.backgroundColor == const Color(0xFF00FFFF))
            .map((s) => s.text)
            .join(),
        'rst it',
      );
      expect(
        spans
            .where((s) => s.style?.color == const Color(0xFFE53935))
            .map((s) => s.text)
            .join(),
        'rst it',
      );
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Report',
      );
      tester.widget<WordAppBar>(find.byType(WordAppBar)).onUndo!();
      await tester.pumpAndSettle();
      expect(toolbar().highlightColor, Colors.transparent);
      tester.widget<WordAppBar>(find.byType(WordAppBar)).onRedo!();
      await tester.pumpAndSettle();
      expect(toolbar().highlightColor, const Color(0xFF00FFFF));
      toolbar().onHighlightColorTap();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('word-color-Không màu')));
      await tester.pumpAndSettle();
      expect(toolbar().highlightColor, Colors.transparent);

      // Use the real toolbar clipboard callbacks, including async platform calls.
      var clipboard = '';
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = (call.arguments as Map)['text'] as String;
          }
          if (call.method == 'Clipboard.getData') return {'text': clipboard};
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      toolbar().onCopy();
      await tester.pumpAndSettle();
      expect(clipboard, 'rst it');
      toolbar().onCut();
      await tester.pumpAndSettle();
      expect(controller.text, 'Fiem');
      toolbar().onPaste();
      await tester.pumpAndSettle();
      expect(controller.text, 'First item');
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Report',
      );
      expect(tester.takeException(), isNull);
    },
  );
}

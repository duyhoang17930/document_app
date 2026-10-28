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
    'font sheet hides keyboard and preserves cell selection, colors and undo/redo',
    (tester) async {
      const keyboardChannel = MethodChannel('document_app/word_keyboard');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        keyboardChannel,
        (_) async => false,
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          keyboardChannel,
          null,
        );
      });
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
              fileService: SandboxFileService(root: directory),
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
      await tester.showKeyboard(field);
      TextEditingController controller() =>
          tester.widget<TextField>(field).controller!;
      controller().selection = const TextSelection(
        baseOffset: 2,
        extentOffset: 8,
      );
      await tester.pump();
      WordEditToolbar toolbar() =>
          tester.widget<WordEditToolbar>(find.byType(WordEditToolbar));
      final fontButton = find.byKey(const ValueKey('word-font-button'));
      final fontMenu = find.byKey(const ValueKey('word-font-menu'));
      final fontList = find.byKey(const ValueKey('word-font-list'));
      expect(tester.testTextInput.isVisible, isTrue);
      addTearDown(tester.view.resetViewInsets);
      tester.view.viewInsets = const FakeViewPadding(bottom: 220);
      await tester.pump();
      await tester.tap(fontButton);
      await tester.pump();
      expect(tester.testTextInput.isVisible, isFalse);
      // The platform can acknowledge hide while the keyboard is animating.
      await tester.pump(const Duration(milliseconds: 350));
      expect(fontMenu, findsNothing);
      // Repeated taps during the transition must not open duplicate sheets.
      await tester.tap(fontButton);
      tester.view.viewInsets = const FakeViewPadding(bottom: 100);
      await tester.pump(const Duration(milliseconds: 100));
      expect(fontMenu, findsNothing);
      tester.view.viewInsets = const FakeViewPadding();
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(fontMenu, findsOneWidget);
      final sheetTopDuringEntry = tester.getTopLeft(fontMenu).dy;
      await tester.pumpAndSettle();
      expect(sheetTopDuringEntry, greaterThan(tester.getTopLeft(fontMenu).dy));
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(
        tester.getBottomLeft(fontMenu).dy,
        closeTo(
          tester.view.physicalSize.height / tester.view.devicePixelRatio,
          1,
        ),
      );
      expect(
        tester.getCenter(fontMenu).dx,
        closeTo(
          tester.view.physicalSize.width / tester.view.devicePixelRatio / 2,
          1,
        ),
      );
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
      await tester.tapAt(tester.getTopLeft(fontMenu).translate(8, -12));
      await tester.pumpAndSettle();
      expect(fontMenu, findsNothing);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(
        controller().selection,
        const TextSelection(baseOffset: 2, extentOffset: 8),
      );
      await tester.tap(fontButton);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('word-font-Arial')));
      await tester.pumpAndSettle();
      expect(toolbar().selectedFont, 'Arial');
      expect(tester.testTextInput.isVisible, isFalse);
      expect(
        controller().selection,
        const TextSelection(baseOffset: 2, extentOffset: 8),
      );
      final toolbarBottom = tester
          .getBottomLeft(find.byType(WordEditToolbar))
          .dy;
      final palette = find.byKey(const ValueKey('word-color-palette'));
      toolbar().onFontColorTap();
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(palette).dy,
        greaterThanOrEqualTo(toolbarBottom),
      );
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(palette, findsNothing);
      expect(
        controller().selection,
        const TextSelection(baseOffset: 2, extentOffset: 8),
      );
      toolbar().onFontColorTap();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('word-color-Red')));
      await tester.pumpAndSettle();
      expect(
        controller().selection,
        const TextSelection(baseOffset: 2, extentOffset: 8),
      );
      expect(toolbar().fontColor, const Color(0xFFF20D17));
      toolbar().onHighlightColorTap();
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(palette).dy,
        greaterThanOrEqualTo(toolbarBottom),
      );
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('word-color-Cyan')));
      await tester.pumpAndSettle();
      expect(toolbar().highlightColor, const Color(0xFF00FFFF));
      final context = tester.element(field);
      final span = controller().buildTextSpan(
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
            .where((s) => s.style?.color == const Color(0xFFF20D17))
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
      await tester.tap(find.byKey(const ValueKey('word-color-No color')));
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
      expect(controller().text, 'Fiem');
      toolbar().onPaste();
      await tester.pumpAndSettle();
      expect(controller().text, 'First item');
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Report',
      );
      expect(tester.takeException(), isNull);
    },
  );
}

import 'dart:io';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/screens/document_editor_page.dart';
import 'package:document_app/src/screens/word_editor_ui.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import '../support/word_test_helpers.dart';

void main() {
  test(
    'WordDrawingModel starts with empty strokes (no red stroke on open)',
    () {
      final model = WordDrawingModel();
      expect(model.strokes, isEmpty);
      expect(model.bounds, isNull);
      expect(model.isSelected, isFalse);
    },
  );

  testWidgets('WordAppBar mode popup menu switches modes', (tester) async {
    String currentMode = 'Edit';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: WordAppBar(
            mode: currentMode,
            modes: const ['Edit', 'Insert', 'Draw', 'Review'],
            onBack: () {},
            canUndo: true,
            canRedo: false,
            onUndo: () {},
            onRedo: null,
            onModeChanged: (newMode) => currentMode = newMode,
            onToggleFit: () {},
            onMore: () {},
            documentName: 'document.docx',
            hasUnsavedChanges: false,
          ),
        ),
      ),
    );

    // Initial label is 'Chỉnh sửa'
    expect(find.text('Edit'), findsOneWidget);

    // Tap the capsule pill to open PopupMenu
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();

    // Menu items are visible
    expect(find.text('Insert'), findsOneWidget);
    expect(find.text('Draw'), findsOneWidget);
    expect(find.text('Review'), findsOneWidget);

    // Tap 'Vẽ' in the popup menu
    await tester.tap(find.text('Draw'));
    await tester.pumpAndSettle();

    expect(currentMode, equals('Draw'));
  });

  testWidgets(
    'DocumentEditorPage opens DOCX without red stroke and switches to Insert/Draw/Review toolbars',
    (tester) async {
      late Directory directory;
      late File file;
      await tester.runAsync(() async {
        directory = await Directory.systemTemp.createTemp('word-editor-test-');
        file = File('${directory.path}/test.docx');
        await file.writeAsBytes(LocalDocumentFactory.docx(text: 'Hello world'));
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

      // Verify initial WordEditToolbar is present
      expect(find.byType(WordEditToolbar), findsOneWidget);

      // Verify drawing overlay has no strokes (issue 1: no red stroke)
      final overlay = tester.widget<WordDrawingOverlay>(
        find.byType(WordDrawingOverlay),
      );
      expect(overlay.drawingModel.strokes, isEmpty);

      // Tap the mode pill to switch mode (issue 4)
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();

      // Switch to 'Chèn' (Insert)
      await tester.tap(find.text('Insert'));
      await tester.pumpAndSettle();

      expect(find.byType(WordInsertToolbar), findsOneWidget);
      expect(find.text('Image'), findsOneWidget);

      // The mode handler itself must dismiss input; opening a menu can
      // already steal focus and otherwise conceal this regression.
      final field = find.byType(TextField).first;
      await tester.enterText(field, 'Typed text before drawing');
      await tester.showKeyboard(field);
      expect(tester.testTextInput.isVisible, isTrue);
      final controller = tester.widget<TextField>(field).controller!;
      tester.widget<WordAppBar>(find.byType(WordAppBar)).onModeChanged!('Draw');
      await tester.pumpAndSettle();

      expect(find.byType(WordDrawToolbar), findsOneWidget);
      expect(find.byKey(const ValueKey('editor-action-word-draw-thickness')), findsOneWidget);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(controller.text, 'Typed text before drawing');

      // Switch to 'Đánh giá' (Review)
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();

      expect(find.byType(WordReviewToolbar), findsOneWidget);
      expect(find.text('Comment'), findsOneWidget);
    },
  );
}

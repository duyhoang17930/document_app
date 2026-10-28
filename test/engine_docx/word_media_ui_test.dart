import 'dart:io';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';
import 'dart:typed_data';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/docx/src/word_document_image.dart';
import 'package:document_app/src/screens/document_editor_page.dart';
import 'package:document_app/src/screens/word_editor_ui.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as image;

import '../support/word_test_helpers.dart';

void main() {
  configureWordTestStorage();
  late Directory root;
  late File file;
  late GoRouter router;
  int picks = 0;

  Future<void> open(WidgetTester tester) async {
    await tester.runAsync(() async {
      root = await Directory.systemTemp.createTemp('word-media-ui-');
      file = File('${root.path}/test.docx');
      await file.writeAsBytes(LocalDocumentFactory.docx(text: 'Original'));
    });
    picks = 0;
    final item = FileItem(
      id: file.path,
      name: 'test.docx',
      type: DocumentFileType.docx,
      location: SandboxLocation(file.path),
      sizeBytes: 0,
      modifiedAt: DateTime.now(),
    );
    router = GoRouter(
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
            fileService: SandboxFileService(root: root),
            wordDraftStore: WordDraftStore(
              root: Directory('${root.path}/private-drafts'),
            ),
            wordImagePicker: (_) async => Uint8List.fromList(
              image.encodePng(
                image.Image(width: 8, height: 4)
                  ..setPixelRgb(0, 0, ++picks * 50, 0, 0),
              ),
            ),
          ),
        ),
      ],
    );
    addTearDown(() async {
      router.dispose();
      await root.delete(recursive: true);
    });
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('Open'));
    await waitForWordEditor(tester);
    tester.widget<WordAppBar>(find.byType(WordAppBar)).onModeChanged!('Insert');
    await tester.pumpAndSettle();
  }

  DocxDocument current(WidgetTester tester) =>
      tester.widget<WordEditorSurface>(find.byType(WordEditorSurface)).document;

  testWidgets(
    'image picker, resize, replacement, full-package undo/redo and save/reopen',
    (tester) async {
      await open(tester);
      await tester.tap(find.text('Image'));
      await waitForWordSave(tester);
      expect(find.byType(WordDocumentImage), findsOneWidget);
      expect(
        tester.widget<WordAppBar>(find.byType(WordAppBar)).hasUnsavedChanges,
        isTrue,
      );
      tester.widget<WordAppBar>(find.byType(WordAppBar)).onUndo!();
      await tester.pumpAndSettle();
      expect(
        current(tester).package.partNames.where((n) => n.endsWith('.png')),
        isEmpty,
      );
      tester.widget<WordAppBar>(find.byType(WordAppBar)).onRedo!();
      await tester.pumpAndSettle();
      expect(find.byType(WordDocumentImage), findsOneWidget);
      await tester.tap(find.byType(WordDocumentImage));
      await tester.pumpAndSettle();
      tester
          .widget<WordInsertToolbar>(find.byType(WordInsertToolbar))
          .onResizeImage!();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(find.byType(TextFormField).first, '160');
      await tester.tap(find.text('Apply'));
      await waitForWordSave(tester);
      expect(current(tester).images.single.width, 160);
      expect(current(tester).images.single.height, 80);
      final firstBytes = current(tester).images.single.bytes;
      tester
          .widget<WordInsertToolbar>(find.byType(WordInsertToolbar))
          .onReplaceImage!();
      await waitForWordSave(tester);
      expect(current(tester).images.single.bytes, isNot(firstBytes));
      final replacement = current(tester).images.single.bytes;
      tester.widget<WordAppBar>(find.byType(WordAppBar)).onBack();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('word-save-choice-save')));
      await tester.pump(const Duration(milliseconds: 300));
      await waitForWordSave(tester);
      late DocxDocument reopened;
      await tester.runAsync(() async {
        reopened = await const DocxEngine().open(file.uri);
      });
      expect(reopened.images.single.bytes, replacement);
      expect(reopened.images.single.width, 160);
      expect(reopened.plainText, 'Original');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('insert table dialog and cell actions participate in undo/redo', (
    tester,
  ) async {
    await open(tester);
    tester
        .widget<WordInsertToolbar>(find.byType(WordInsertToolbar))
        .onInsertTable!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextFormField).first, '0');
    await tester.tap(find.text('Apply'));
    await tester.pump();
    expect(find.byType(AppDialog), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, '2');
    await tester.tap(find.text('Apply'));
    await waitForWordSave(tester);
    expect(current(tester).paragraphs, hasLength(5));
    expect(
      tester
          .widget<WordInsertToolbar>(find.byType(WordInsertToolbar))
          .isInTable,
      isTrue,
    );
    tester
        .widget<WordInsertToolbar>(find.byType(WordInsertToolbar))
        .onTableAction!('mergeRight');
    await waitForWordSave(tester);
    expect(current(tester).documentXml, contains('gridSpan'));
    tester.widget<WordAppBar>(find.byType(WordAppBar)).onUndo!();
    await tester.pumpAndSettle();
    expect(current(tester).documentXml, isNot(contains('gridSpan')));
    tester.widget<WordAppBar>(find.byType(WordAppBar)).onUndo!();
    await tester.pumpAndSettle();
    expect(current(tester).paragraphs, hasLength(1));
    expect(tester.takeException(), isNull);
  });
}

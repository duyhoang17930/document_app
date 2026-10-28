import 'package:document_app/src/screens/word_editor_ui.dart';
import 'dart:io';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/src/screens/document_editor_page.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import '../support/word_test_helpers.dart';

void main() {
  configureWordTestStorage();
  for (final action in ['Discard', 'Save', 'Keep editing']) {
    testWidgets('Word back: $action', (tester) async {
      late Directory directory;
      late File file;
      await tester.runAsync(() async {
        directory = await Directory.systemTemp.createTemp('word-save-flow-');
        file = File('${directory.path}/test.docx');
        await file.writeAsBytes(LocalDocumentFactory.docx(text: 'Original'));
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
      await tester.enterText(find.byType(TextField).first, 'Changed');
      await tester.pump();
      expect(
        tester.widget<WordAppBar>(find.byType(WordAppBar)).hasUnsavedChanges,
        isTrue,
      );
      tester.widget<WordAppBar>(find.byType(WordAppBar)).onBack();
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        if (action == 'Keep editing') {
          await tester.tapAt(const Offset(10, 10));
        } else if (action == 'Save') {
          await tester.tap(find.byKey(const ValueKey('word-save-choice-save')));
        } else {
          await tester.tap(
            find.byKey(const ValueKey('word-save-choice-discard')),
          );
        }
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await waitForWordSave(tester);
      if (action == 'Keep editing') {
        expect(find.byType(DocumentEditorPage), findsOneWidget);
        expect(
          tester.widget<WordAppBar>(find.byType(WordAppBar)).readOnly,
          isFalse,
        );
      } else {
        expect(find.byType(DocumentEditorPage), findsOneWidget);
        expect(
          tester.widget<WordAppBar>(find.byType(WordAppBar)).readOnly,
          isTrue,
        );
        tester.widget<WordAppBar>(find.byType(WordAppBar)).onBack();
        await tester.pumpAndSettle();
        expect(find.byType(DocumentEditorPage), findsNothing);
      }
      await tester.runAsync(() async {
        final model = await const DocxEngine().open(Uri.file(file.path));
        expect(model.plainText, action == 'Save' ? 'Changed' : 'Original');
      });
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}

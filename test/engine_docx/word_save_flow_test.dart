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
  for (final action in ['Discard and exit', 'Save and exit', 'Keep editing']) {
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
      expect(find.text('Unsaved changes'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.text(action));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await waitForWordSave(tester);
      if (action == 'Keep editing') {
        expect(find.byType(DocumentEditorPage), findsOneWidget);
      } else {
        expect(find.byType(DocumentEditorPage), findsNothing);
      }
      await tester.runAsync(() async {
        final model = await const DocxEngine().open(Uri.file(file.path));
        expect(
          model.plainText,
          action == 'Save and exit' ? 'Changed' : 'Original',
        );
      });
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}

import 'dart:io';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';
import 'package:document_app/engines/docx/src/persistence/word_save_config.dart';
import 'package:document_app/src/screens/document_editor_page.dart';
import 'package:document_app/src/screens/word_editor_ui.dart';
import 'package:document_app/src/screens/word_review_panel.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import '../support/word_test_helpers.dart';

void main() {
  configureWordTestStorage();
  testWidgets(
    'review toggles dirty state, adds comments, navigates, rejects, undoes and saves',
    (tester) async {
      late Directory root;
      late File file;
      await tester.runAsync(() async {
        root = await Directory.systemTemp.createTemp('review-flow-');
        file = File('${root.path}/review.docx');
        await file.writeAsBytes(LocalDocumentFactory.docx(text: 'Original'));
      });
      final item = FileItem(
        id: file.path,
        name: 'review.docx',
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
              fileService: SandboxFileService(root: root),
              // This test exercises manual save. Autosave scheduling has its
              // own integration suite and must not race these UI assertions.
              wordAutosaveConfig: const WordAutosaveConfig(
                debounce: Duration(minutes: 5),
                maxWait: Duration(minutes: 5),
              ),
              wordDraftStore: WordDraftStore(
                root: Directory('${root.path}/drafts'),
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
      tester.widget<WordAppBar>(find.byType(WordAppBar)).onModeChanged!(
        'Review',
      );
      await tester.pumpAndSettle();
      WordReviewToolbar toolbar() =>
          tester.widget(find.byType(WordReviewToolbar));
      toolbar().onToggleTrackChanges();
      await tester.pumpAndSettle();
      expect(toolbar().trackChanges, isTrue);
      expect(
        tester.widget<WordAppBar>(find.byType(WordAppBar)).hasUnsavedChanges,
        isTrue,
      );
      // Tracking alone modifies settings, not document.xml. It must be undoable.
      tester.widget<WordAppBar>(find.byType(WordAppBar)).onUndo!();
      await tester.pumpAndSettle();
      expect(toolbar().trackChanges, isFalse);
      expect(
        tester.widget<WordAppBar>(find.byType(WordAppBar)).hasUnsavedChanges,
        isFalse,
      );
      toolbar().onToggleTrackChanges();
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Changed');
      await tester.pumpAndSettle();
      final changes = tester
          .widget<WordReviewPanel>(find.byType(WordReviewPanel))
          .state
          .changes;
      expect(changes, isNotEmpty);
      expect(toolbar().hasSelection, isFalse);
      toolbar().onNextChange!();
      await tester.pumpAndSettle();
      expect(toolbar().hasSelection, isTrue);
      for (final change in changes) {
        tester
            .widget<WordReviewPanel>(find.byType(WordReviewPanel))
            .onChange(change.id);
        await tester.pumpAndSettle();
        toolbar().onReject();
        await tester.pumpAndSettle();
      }
      expect(find.text('Original'), findsOneWidget);
      toolbar().onComment();
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AppDialog),
          matching: find.byType(TextField),
        ),
        'Review comment',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<WordReviewPanel>(find.byType(WordReviewPanel))
            .state
            .comments
            .single
            .text,
        'Review comment',
      );
      final commentId = tester
          .widget<WordReviewPanel>(find.byType(WordReviewPanel))
          .state
          .comments
          .single
          .id;
      tester
          .widget<WordReviewPanel>(find.byType(WordReviewPanel))
          .onEditComment!(commentId);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AppDialog),
          matching: find.byType(TextField),
        ),
        'Updated review',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<WordReviewPanel>(find.byType(WordReviewPanel))
            .state
            .comments
            .single
            .text,
        'Updated review',
      );
      tester.widget<WordAppBar>(find.byType(WordAppBar)).onUndo!();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<WordReviewPanel>(find.byType(WordReviewPanel))
            .state
            .comments
            .single
            .text,
        'Review comment',
      );
      tester
          .widget<WordReviewPanel>(find.byType(WordReviewPanel))
          .onDeleteComment!(commentId);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<WordReviewPanel>(find.byType(WordReviewPanel))
            .state
            .comments,
        isEmpty,
      );
      tester.widget<WordAppBar>(find.byType(WordAppBar)).onUndo!();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<WordReviewPanel>(find.byType(WordReviewPanel))
            .state
            .comments
            .single
            .id,
        commentId,
      );
      toolbar().onPrevious();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<WordReviewPanel>(find.byType(WordReviewPanel))
            .state
            .activeCommentId,
        isNotNull,
      );
      tester.widget<WordAppBar>(find.byType(WordAppBar)).onUndo!();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<WordReviewPanel>(find.byType(WordReviewPanel))
            .state
            .comments,
        isEmpty,
      );
      tester.widget<WordAppBar>(find.byType(WordAppBar)).onRedo!();
      await tester.pumpAndSettle();
      tester.widget<WordAppBar>(find.byType(WordAppBar)).onBack();
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('word-save-choice-save')));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await waitForWordSave(tester);
      await tester.runAsync(() async {
        final reopened = await const DocxEngine().open(Uri.file(file.path));
        expect(reopened.plainText, 'Original');
        expect(reopened.trackChanges, isTrue);
        expect(reopened.reviewComments.single.text, 'Review comment');
        expect(reopened.reviewState.changes, isEmpty);
      });
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

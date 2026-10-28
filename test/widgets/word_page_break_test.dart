import 'dart:io';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';
import 'package:document_app/engines/docx/src/persistence/word_save_config.dart';
import 'package:document_app/src/screens/document_editor_page.dart';
import 'package:document_app/src/screens/word_editor_ui.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';
import '../support/word_test_helpers.dart';

void main() {
  configureWordTestStorage();
  testWidgets('physical shortcut and Insert button use history and real save', (
    tester,
  ) async {
    late Directory root;
    late File file;
    await tester.runAsync(() async {
      root = await Directory.systemTemp.createTemp('page-break-ui-');
      file = File('${root.path}/test.docx');
      await file.writeAsBytes(LocalDocumentFactory.docx(text: 'Đầu cuối 😀'));
    });
    addTearDown(() => root.delete(recursive: true));
    final item = FileItem(
      id: file.path,
      name: 'test.docx',
      type: DocumentFileType.docx,
      location: SandboxLocation(file.path),
      sizeBytes: 0,
      modifiedAt: DateTime.now(),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: DocumentEditorPage(
          item: item,
          fileService: SandboxFileService(root: root),
          wordDraftStore: WordDraftStore(
            root: Directory('${root.path}/drafts'),
          ),
          wordAutosaveConfig: const WordAutosaveConfig(
            debounce: Duration(minutes: 5),
            maxWait: Duration(minutes: 5),
          ),
        ),
      ),
    );
    await waitForWordEditor(tester);
    DocxDocument doc() => tester
        .widget<WordEditorSurface>(find.byType(WordEditorSurface))
        .document;
    int count() => doc().xml
        .findAllElements('w:br')
        .where(
          (e) => e.getAttribute('type', namespace: e.namespaceUri) == 'page',
        )
        .length;
    await tester.tap(find.byType(TextField).first);
    final controller = tester
        .widget<TextField>(find.byType(TextField).first)
        .controller!;
    controller.selection = const TextSelection.collapsed(offset: 4);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(count(), 1);
    expect(doc().selectionRange, (5, 5));
    expect(
      tester
          .state<WordEditorSurfaceState>(find.byType(WordEditorSurface))
          .getPageInfo(),
      (currentPage: 2, pageCount: 2),
    );
    expect(
      tester.widget<WordAppBar>(find.byType(WordAppBar)).hasUnsavedChanges,
      isTrue,
    );
    tester.widget<WordAppBar>(find.byType(WordAppBar)).onUndo!();
    await tester.pumpAndSettle();
    expect(count(), 0);
    tester.widget<WordAppBar>(find.byType(WordAppBar)).onRedo!();
    await tester.pumpAndSettle();
    expect(count(), 1);
    tester.widget<WordAppBar>(find.byType(WordAppBar)).onModeChanged!('Insert');
    await tester.pumpAndSettle();
    tester
        .widget<WordInsertToolbar>(find.byType(WordInsertToolbar))
        .onInsertPageBreak!();
    await tester.pumpAndSettle();
    expect(count(), 2);
    // Composing text is left to the IME, without a page-break transaction.
    controller.value = controller.value.copyWith(
      composing: const TextRange(start: 0, end: 3),
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(count(), 2);
    controller.clearComposing();
    // Save the exact live package through the same engine boundary.
    await tester.runAsync(() async {
      await const DocxEngine().save(doc(), Uri.file(file.path));
      final reopened = await const DocxEngine().open(Uri.file(file.path));
      expect(
        reopened.xml
            .findAllElements('w:br')
            .where(
              (e) =>
                  e.getAttribute('type', namespace: e.namespaceUri) == 'page',
            ),
        hasLength(2),
      );
    });
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'page break is included in automatic draft without changing source',
    (tester) async {
      late Directory root;
      late File file;
      await tester.runAsync(() async {
        root = await Directory.systemTemp.createTemp('page-break-autosave-');
        file = File('${root.path}/source.docx');
        await file.writeAsBytes(
          LocalDocumentFactory.docx(text: 'Before After'),
        );
      });
      addTearDown(() => root.delete(recursive: true));
      final drafts = WordDraftStore(root: Directory('${root.path}/drafts'));
      final item = FileItem(
        id: file.path,
        name: 'source.docx',
        type: DocumentFileType.docx,
        location: SandboxLocation(file.path),
        sizeBytes: 0,
        modifiedAt: DateTime.now(),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: DocumentEditorPage(
            item: item,
            fileService: SandboxFileService(root: root),
            initialMode: 'Insert',
            wordDraftStore: drafts,
            wordAutosaveConfig: const WordAutosaveConfig(
              debounce: Duration(milliseconds: 100),
              maxWait: Duration(milliseconds: 300),
            ),
          ),
        ),
      );
      await waitForWordEditor(tester);
      await tester.tap(find.byType(TextField).first);
      final field = tester
          .widget<TextField>(find.byType(TextField).first)
          .controller!;
      field.selection = const TextSelection.collapsed(offset: 7);
      await tester.pump();
      tester
          .widget<WordInsertToolbar>(find.byType(WordInsertToolbar))
          .onInsertPageBreak!();
      await tester.pump(const Duration(seconds: 1));
      final dynamic state = tester.state(find.byType(DocumentEditorPage));
      final dynamic saver = state.wordSaveCoordinator;
      await tester.runAsync(() async {
        final deadline = DateTime.now().add(const Duration(seconds: 30));
        while (saver.draftRevision < saver.revision &&
            DateTime.now().isBefore(deadline)) {
          await tester.pump();
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        expect(saver.draftRevision, saver.revision);
        final source = await file.readAsBytes();
        expect(
          (await const DocxEngine().open(file.uri)).plainText,
          'Before After',
        );
        final draft = await drafts.read(
          item.id,
          wordSourceHash(source),
          sourceBytes: source,
        );
        expect(draft.kind, WordDraftKind.available);
        final restored = DocxDocument(OoxmlPackage.open(draft.bytes!));
        expect(
          restored.xml
              .findAllElements('w:br')
              .where(
                (e) =>
                    e.getAttribute('type', namespace: e.namespaceUri) == 'page',
              ),
          hasLength(1),
        );
      });
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

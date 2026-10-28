import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';
import 'package:document_app/src/screens/document_editor_page.dart';
import 'package:document_app/src/screens/word_editor_ui.dart';
import 'package:document_app/src/services/local_document_library.dart';
import '../support/word_test_helpers.dart';

class GatedDraftFiles extends DocxFileStore {
  final entered = Completer<void>(), release = Completer<void>();
  int writes = 0;
  @override
  Future<void> write(Uri target, Uint8List bytes) async {
    writes++;
    if (!entered.isCompleted) entered.complete();
    await release.future;
    await super.write(target, bytes);
  }
}

Future<void> waitUntil(WidgetTester tester, bool Function() ready) async {
  await tester.runAsync(() async {
    final deadline = DateTime.now().add(const Duration(seconds: 30));
    while (!ready() && DateTime.now().isBefore(deadline)) {
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  });
  String? diagnostic;
  if (find.byType(DocumentEditorPage).evaluate().isNotEmpty) {
    final dynamic state = tester.state(find.byType(DocumentEditorPage));
    final saves = state.wordSaveCoordinator;
    diagnostic =
        'phase=${saves?.phase}, revision=${saves?.revision}, source=${saves?.sourceRevision}, draft=${saves?.draftRevision}';
  }
  expect(ready(), isTrue, reason: diagnostic);
}

bool hasDraftSavedStatus(WidgetTester tester) {
  final status = tester.widget<Semantics>(
    find
        .ancestor(
          of: find.byKey(const ValueKey('word-save-status')),
          matching: find.byType(Semantics),
        )
        .first,
  );
  return status.properties.label?.contains('Draft saved.') ?? false;
}

void main() {
  configureWordTestStorage();
  late Directory root;
  late File source;
  late String documentId;
  late WordDraftStore drafts;
  Future<void> setup(WidgetTester tester, {DocxFileStore? draftFiles}) async {
    await tester.runAsync(() async {
      root = await Directory.systemTemp.createTemp('word-autosave-ui-');
      source = File('${root.path}/source.docx');
      documentId = root.path;
      await source.writeAsBytes(LocalDocumentFactory.docx(text: 'Original'));
    });
    drafts = WordDraftStore(
      root: Directory('${root.path}/private-drafts'),
      files: draftFiles ?? const DocxFileStore(),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await root.delete(recursive: true);
    });
  }

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DocumentEditorPage(
          fileService: SandboxFileService(root: root),
          item: FileItem(
            id: documentId,
            name: 'source.docx',
            type: DocumentFileType.docx,
            location: SandboxLocation(source.path),
            sizeBytes: 0,
            modifiedAt: DateTime(2026),
          ),
          wordDraftStore: drafts,
        ),
      ),
    );
  }

  Future<void> save(WidgetTester tester) async {
    tester.widget<WordAppBar>(find.byType(WordAppBar)).onMore();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pump();
    await waitUntil(
      tester,
      () => !tester.widget<WordAppBar>(find.byType(WordAppBar)).isSaving,
    );
    final dynamic state = tester.state(find.byType(DocumentEditorPage));
    final saves = state.wordSaveCoordinator;
    debugPrint(
      '[WordSaveMetrics] captureMs=${saves.lastCaptureDuration.inMilliseconds}, commitMs=${saves.lastCommitDuration.inMilliseconds}',
    );
  }

  testWidgets(
    'typing continues during draft write; recover, save, reopen and save again',
    (tester) async {
      final gate = GatedDraftFiles();
      await setup(tester, draftFiles: gate);
      await open(tester);
      await waitForWordEditor(tester);
      await tester.enterText(find.byType(TextField).first, 'Snapshot one');
      await tester.pump(const Duration(seconds: 2));
      await waitUntil(tester, () => gate.entered.isCompleted);
      expect(
        tester.widget<WordAppBar>(find.byType(WordAppBar)).isSaving,
        isFalse,
      );
      await tester.enterText(
        find.byType(TextField).first,
        'Typed while saving',
      );
      await tester.pump(const Duration(seconds: 2));
      gate.release.complete();
      // The pending newer revision now waits for a fresh quiet interval instead
      // of starting another full export immediately after a slow draft commit.
      final dynamic editorState = tester.state(find.byType(DocumentEditorPage));
      await waitUntil(tester, () => !editorState.wordSaveCoordinator.busy);
      await tester.pump(const Duration(seconds: 2));
      await waitUntil(
        tester,
        () => gate.writes >= 2 && hasDraftSavedStatus(tester),
      );
      await tester.runAsync(() async {
        expect(
          (await const DocxEngine().open(source.uri)).plainText,
          'Original',
        );
        final draft = await drafts.read(
          documentId,
          wordSourceHash(await source.readAsBytes()),
        );
        expect(
          DocxDocument(OoxmlPackage.open(draft.bytes!)).plainText,
          'Typed while saving',
        );
      });
      expect(
        tester.widget<WordAppBar>(find.byType(WordAppBar)).hasUnsavedChanges,
        isTrue,
      );
      await tester.pumpWidget(const SizedBox());
      await open(tester);
      await waitUntil(
        tester,
        () => find.text('Recover Word draft').evaluate().isNotEmpty,
      );
      await tester.tap(find.text('Restore'));
      await waitForWordEditor(tester);
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Typed while saving',
      );
      await save(tester);
      await tester.runAsync(() async {
        expect(
          (await const DocxEngine().open(source.uri)).plainText,
          'Typed while saving',
        );
        expect(
          (await drafts.read(
            documentId,
            wordSourceHash(await source.readAsBytes()),
            sourceBytes: await source.readAsBytes(),
          )).kind,
          WordDraftKind.none,
        );
      });
      await tester.pumpWidget(const SizedBox());
      await open(tester);
      await waitForWordEditor(tester);
      await tester.enterText(
        find.byType(TextField).first,
        'Second source save',
      );
      await save(tester);
      await tester.runAsync(() async {
        expect(
          (await const DocxEngine().open(source.uri)).plainText,
          'Second source save',
        );
      });
    },
  );

  testWidgets(
    'discard draft opens source; corrupt draft cannot block valid source',
    (tester) async {
      await setup(tester);
      await tester.runAsync(() async {
        await drafts.write(
          documentId: documentId,
          sourceHash: wordSourceHash(await source.readAsBytes()),
          session: 'old',
          revision: 1,
          bytes: LocalDocumentFactory.docx(text: 'Recovered content'),
        );
      });
      await open(tester);
      await waitUntil(
        tester,
        () => find.text('Recover Word draft').evaluate().isNotEmpty,
      );
      await tester.tap(find.text('Discard draft'));
      await waitForWordEditor(tester);
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Original',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        final target = await drafts.file(documentId);
        await target.writeAsBytes([0]);
      });
      await open(tester);
      await waitForWordEditor(tester);
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Original',
      );
      expect(find.textContaining('damaged draft'), findsOneWidget);
    },
  );

  testWidgets(
    'externally changed source opens without applying or replacing conflicting draft',
    (tester) async {
      await setup(tester);
      await tester.runAsync(() async {
        await drafts.write(
          documentId: documentId,
          sourceHash: 'another-source-version',
          session: 'old',
          revision: 5,
          bytes: LocalDocumentFactory.docx(text: 'Conflicting draft'),
        );
      });
      await open(tester);
      await waitUntil(
        tester,
        () => find.text('Open source').evaluate().isNotEmpty,
      );
      await tester.tap(find.text('Open source'));
      await waitForWordEditor(tester);
      await tester.enterText(find.byType(TextField).first, 'New session edits');
      await tester.pump(const Duration(seconds: 16));
      await tester.runAsync(() async {
        final draft = await drafts.read(
          documentId,
          wordSourceHash(await source.readAsBytes()),
        );
        expect(draft.kind, WordDraftKind.conflict);
        expect(draft.session, 'old');
        expect(
          (await const DocxEngine().open(source.uri)).plainText,
          'Original',
        );
      });
    },
  );

  testWidgets('background flush bypasses debounce and IME input keeps focus', (
    tester,
  ) async {
    final gate = GatedDraftFiles();
    await setup(tester, draftFiles: gate);
    await open(tester);
    await waitForWordEditor(tester);
    await tester.showKeyboard(find.byType(TextField).first);
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'tiếng Việt',
        selection: TextSelection.collapsed(offset: 10),
        composing: TextRange(start: 0, end: 10),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 300));
    expect(gate.entered.isCompleted, isFalse);
    expect(tester.testTextInput.isVisible, isTrue);
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'tiếng Việt',
        selection: TextSelection.collapsed(offset: 10),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await waitUntil(tester, () => gate.entered.isCompleted);
    gate.release.complete();
    await waitUntil(tester, () => hasDraftSavedStatus(tester));
    await tester.enterText(find.byType(TextField).first, 'Background revision');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    await waitUntil(
      tester,
      () => gate.writes >= 2 && hasDraftSavedStatus(tester),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.runAsync(() async {
      final draft = await drafts.read(
        documentId,
        wordSourceHash(await source.readAsBytes()),
      );
      expect(
        DocxDocument(OoxmlPackage.open(draft.bytes!)).plainText,
        'Background revision',
      );
      expect((await const DocxEngine().open(source.uri)).plainText, 'Original');
    });
  });
}

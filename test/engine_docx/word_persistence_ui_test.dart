import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/docx/src/docx_preservation_failure.dart';
import 'package:document_app/engines/docx/src/persistence/word_snapshot_builder.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/screens/document_editor_page.dart';
import 'package:document_app/src/l10n/word_localizations.dart';
import 'package:document_app/src/screens/word_editor_ui.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/word_test_helpers.dart';

class ControlledStore extends DocxFileStore {
  final entered = Completer<void>();
  final release = Completer<void>();
  bool fail = false;
  @override
  Future<void> write(Uri target, Uint8List bytes) async {
    entered.complete();
    await release.future;
    if (fail) throw const FileSystemException('Simulated disk failure');
    await super.write(target, bytes);
  }
}

class RejectedSnapshotStore extends DocxFileStore {
  int captures = 0;
  @override
  Future<Uint8List> snapshot(OoxmlPackage package) async {
    captures++;
    await super.snapshot(package);
    throw WordSnapshotFailure(
      'preservation',
      PreservationFailure(
        code: 'protected-structure-changed',
        operation: 'protected-xml',
        part: 'word/document.xml',
        element: 'w:sdtPr',
        expected: 1,
        actual: 0,
      ),
      '',
    );
  }
}

void main() {
  configureWordTestStorage();
  late Directory root;
  late File source;
  late GoRouter router;
  late SandboxFileService files;
  late SandboxFileService saveAsFiles;

  Future<void> open(
    WidgetTester tester, {
    DocxFileStore store = const DocxFileStore(),
  }) async {
    await tester.runAsync(() async {
      root = await Directory.systemTemp.createTemp('word-ui-persistence-');
      source = File('${root.path}/test.docx');
      await source.writeAsBytes(LocalDocumentFactory.docx(text: 'Original'));
    });
    files = SandboxFileService(root: root);
    saveAsFiles = SandboxFileService(root: Directory('${root.path}/copies'));
    final item = FileItem(
      id: source.path,
      name: 'test.docx',
      type: DocumentFileType.docx,
      location: SandboxLocation(source.path),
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
            fileService: files,
            wordDraftStore: WordDraftStore(
              root: Directory('${root.path}/private-drafts'),
            ),
            wordFileStore: store,
            saveAsFiles: saveAsFiles,
          ),
        ),
      ],
    );
    addTearDown(() async {
      router.dispose();
      for (final item
          in await LocalDocumentLibrary.instance.repository.list()) {
        if (item.id.startsWith(root.path)) {
          await LocalDocumentLibrary.instance.repository.delete(item.id);
        }
      }
      await root.delete(recursive: true);
    });
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('Open'));
    await waitForWordEditor(tester);
  }

  Future<void> saveAsDialog(WidgetTester tester) async {
    tester.widget<WordAppBar>(find.byType(WordAppBar)).onMore();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save as'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.text('Enter a new file name'),
      ),
      findsOneWidget,
    );
  }

  testWidgets('failed Save and exit keeps editor open and original intact', (
    tester,
  ) async {
    final store = ControlledStore()..fail = true;
    await open(tester, store: store);
    await tester.enterText(find.byType(TextField).first, 'Changed');
    await tester.pump();
    tester.widget<WordAppBar>(find.byType(WordAppBar)).onBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('word-save-choice-save')));
    await tester.pump();
    store.release.complete();
    await waitForWordSave(tester);
    expect(find.byType(DocumentEditorPage), findsOneWidget);
    expect(
      tester.widget<WordAppBar>(find.byType(WordAppBar)).hasUnsavedChanges,
      isTrue,
    );
    await tester.runAsync(() async {
      expect((await const DocxEngine().open(source.uri)).plainText, 'Original');
    });
  });

  testWidgets(
    'preservation failure pauses autosave and failed exit keeps changes',
    (tester) async {
      final store = RejectedSnapshotStore();
      await open(tester, store: store);
      await tester.enterText(find.byType(TextField).first, 'Still unsaved');
      await tester.pump(const Duration(seconds: 2));
      final dynamic state = tester.state(find.byType(DocumentEditorPage));
      await tester.runAsync(() async {
        final deadline = DateTime.now().add(const Duration(seconds: 30));
        while (state.wordSaveCoordinator.lastError == null &&
            DateTime.now().isBefore(deadline)) {
          await tester.pump();
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await tester.pump();
      expect(state.wordSaveCoordinator.draftRetryPaused, isTrue);
      expect(find.textContaining('Automatic retries paused'), findsOneWidget);
      expect(find.textContaining('you can still save manually'), findsNothing);
      expect(
        state.wordSaveCoordinator.failureDetail,
        'preservation/protected-structure-changed',
      );
      await tester.pump(const Duration(minutes: 2));
      expect(store.captures, 1);
      tester.widget<WordAppBar>(find.byType(WordAppBar)).onBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('word-save-choice-save')));
      await tester.runAsync(() async {
        final deadline = DateTime.now().add(const Duration(seconds: 10));
        while (store.captures < 2 && DateTime.now().isBefore(deadline)) {
          await tester.pump();
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      expect(store.captures, 2);
      await waitForWordSave(tester);
      expect(find.byType(DocumentEditorPage), findsOneWidget);
      String? clipboard;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final copyDiagnostics = WordLocalizations.of(
        tester.element(find.byType(DocumentEditorPage)),
      ).wordCopySaveDiagnostics;
      await tester.tap(find.text(copyDiagnostics));
      await tester.pump();
      final diagnostic = jsonDecode(clipboard!) as Map;
      expect(diagnostic['preservationCode'], 'protected-structure-changed');
      expect(diagnostic['part'], 'word/document.xml');
      expect(diagnostic.toString(), isNot(contains('Still unsaved')));
      expect(diagnostic.toString(), isNot(contains(source.path)));
      expect(
        tester.widget<WordAppBar>(find.byType(WordAppBar)).hasUnsavedChanges,
        isTrue,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Still unsaved',
      );
      await tester.runAsync(() async {
        expect(
          (await const DocxEngine().open(source.uri)).plainText,
          'Original',
        );
      });
    },
  );

  testWidgets(
    'changes arriving during save remain dirty and do not enter its snapshot',
    (tester) async {
      final store = ControlledStore();
      await open(tester, store: store);
      await tester.enterText(find.byType(TextField).first, 'Snapshot');
      await tester.pump();
      tester.widget<WordAppBar>(find.byType(WordAppBar)).onBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('word-save-choice-save')));
      await tester.pump();
      await tester.runAsync(() async {
        final deadline = DateTime.now().add(const Duration(seconds: 10));
        while (!store.entered.isCompleted &&
            DateTime.now().isBefore(deadline)) {
          await tester.pump();
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      expect(store.entered.isCompleted, isTrue);
      // Simulate an already queued edit/IME event after the save snapshot.
      await tester.enterText(find.byType(TextField).first, 'Later edit');
      await tester.pump();
      store.release.complete();
      await waitForWordSave(tester);
      expect(find.byType(DocumentEditorPage), findsOneWidget);
      expect(
        tester.widget<WordAppBar>(find.byType(WordAppBar)).hasUnsavedChanges,
        isTrue,
      );
      await tester.runAsync(() async {
        expect(
          (await const DocxEngine().open(source.uri)).plainText,
          'Snapshot',
        );
      });
    },
  );

  testWidgets('Save as creates an edited copy while original stays dirty', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(find.byType(TextField).first, 'Edited copy');
    await tester.pump();
    await saveAsDialog(tester);
    await tester.enterText(
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.byType(TextField),
      ),
      'Report',
    );
    await tester.tap(find.byKey(const ValueKey('word-save-as-confirm')));
    await waitForWordSave(tester);
    expect(
      tester.widget<WordAppBar>(find.byType(WordAppBar)).hasUnsavedChanges,
      isTrue,
    );
    await tester.runAsync(() async {
      expect((await const DocxEngine().open(source.uri)).plainText, 'Original');
      expect(
        (await const DocxEngine().open(
          Uri.file('${root.path}/copies/Report.docx'),
        )).plainText,
        'Edited copy',
      );
    });
  });

  testWidgets(
    'cancelling Save as releases the save lock without creating a file',
    (tester) async {
      await open(tester);
      await saveAsDialog(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<WordAppBar>(find.byType(WordAppBar)).isSaving,
        isFalse,
      );
      await tester.runAsync(() async {
        expect(await Directory('${root.path}/copies').exists(), isFalse);
      });
    },
  );
}

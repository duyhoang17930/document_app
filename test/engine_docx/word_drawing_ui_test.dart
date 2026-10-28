import 'dart:io';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as image;
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_layer.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_geometry.dart';
import 'package:document_app/engines/docx/src/drawing/docx_drawing_codec.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/screens/document_editor_page.dart';
import 'package:document_app/src/screens/word_editor_ui.dart';
import 'package:document_app/src/services/local_document_library.dart';
import '../support/word_test_helpers.dart';

class _FailingStore extends DocxFileStore {
  @override
  Future<void> write(Uri target, Uint8List bytes) async =>
      throw const FileSystemException('Simulated interrupted save');
}

void main() {
  configureWordTestStorage();
  late Directory root;
  late File file;
  late GoRouter router;
  WordAppBar bar(WidgetTester t) =>
      t.widget<WordAppBar>(find.byType(WordAppBar));
  WordDrawingOverlay overlay(WidgetTester t) =>
      t.widget<WordDrawingOverlay>(find.byType(WordDrawingOverlay));
  Future<void> open(
    WidgetTester t, {
    DocxFileStore? store,
    bool longDocument = false,
  }) async {
    await t.runAsync(() async {
      root = await Directory.systemTemp.createTemp('word-drawing-ui-');
      file = File('${root.path}/test.docx');
      final doc = DocxDocument(
        OoxmlPackage.open(LocalDocumentFactory.docx(text: 'Original')),
      );
      if (longDocument) {
        for (var i = 0; i < 35; i++) {
          doc.appendPlainText('Paragraph $i');
        }
      }
      await file.writeAsBytes(doc.package.encode());
    });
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
          builder: (c, _) => Scaffold(
            body: TextButton(
              onPressed: () => c.push('/editor'),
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
            wordFileStore: store ?? const DocxFileStore(),
            saveAsFiles: SandboxFileService(
              root: Directory('${root.path}/copies'),
            ),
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
    await t.pumpWidget(MaterialApp.router(routerConfig: router));
    await t.tap(find.text('Open'));
    await waitForWordEditor(t);
    bar(t).onModeChanged!('Draw');
    await t.pumpAndSettle();
    expect(overlay(t).anchors, isNotEmpty);
  }

  Future<void> draw(WidgetTester t) async {
    await t.dragFrom(
      t.getCenter(find.byType(WordDrawingOverlay)),
      const Offset(60, 30),
    );
    await t.pumpAndSettle();
    expect(overlay(t).drawingModel.strokes, isNotEmpty);
  }

  testWidgets(
    'finishing keeps each vector independently editable after reopen and save twice',
    (t) async {
      await open(t, longDocument: true);
      await draw(t);
      await t.dragFrom(
        t.getCenter(find.byType(WordDrawingOverlay)) + const Offset(0, 70),
        const Offset(50, 20),
      );
      await t.pumpAndSettle();
      final before = overlay(t).drawingModel.encode();
      expect(overlay(t).drawingModel.strokes.length, 2);
      t.widget<WordDrawToolbar>(find.byType(WordDrawToolbar)).onInsert!();
      await t.pumpAndSettle();
      expect(overlay(t).isDrawingEnabled, isFalse);
      expect(overlay(t).drawingModel.encode(), before);
      final other = overlay(t).drawingModel.strokes.first.toJson();
      final id = overlay(t).drawingModel.strokes.last.id;
      t.widget<WordDrawToolbar>(find.byType(WordDrawToolbar)).onDelete!();
      await t.pumpAndSettle();
      expect(overlay(t).drawingModel.strokes.single.toJson(), other);
      bar(t).onUndo!();
      await t.pumpAndSettle();
      expect(overlay(t).drawingModel.strokes.last.id, id);
      for (var pass = 0; pass < 2; pass++) {
        bar(t).onBack();
        await t.pumpAndSettle();
        if (pass == 0) {
          await t.tap(find.byKey(const ValueKey('word-save-choice-save')));
          await waitForWordSave(t);
        }
        // Finishing the edit session returns to the read-only editor. A
        // second back action leaves that route before reopening the file.
        expect(bar(t).readOnly, isTrue);
        bar(t).onBack();
        await t.pumpAndSettle();
        expect(find.byType(DocumentEditorPage), findsNothing);
        await t.tap(find.text('Open'));
        await waitForWordEditor(t);
        expect(overlay(t).drawingModel.encode(), before);
        expect(bar(t).hasUnsavedChanges, isFalse);
        await t.runAsync(() async {
          expect(
            DocxDocument(
              OoxmlPackage.open(await file.readAsBytes()),
            ).images.length,
            2,
          );
        });
      }
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'draw/move/clear undo and redo; save and reopen editable vectors once',
    (t) async {
      await open(t);
      await draw(t);
      expect(bar(t).hasUnsavedChanges, isTrue);
      final ink = overlay(t).drawingModel.encode();
      bar(t).onUndo!();
      await t.pumpAndSettle();
      expect(overlay(t).drawingModel.strokes, isEmpty);
      expect(bar(t).hasUnsavedChanges, isFalse);
      bar(t).onRedo!();
      await t.pumpAndSettle();
      expect(overlay(t).drawingModel.encode(), ink);
      final toolbar = t.widget<WordDrawToolbar>(find.byType(WordDrawToolbar));
      toolbar.onToggleDraw();
      await t.pumpAndSettle();
      await t.dragFrom(
        t.getCenter(find.byType(WordDrawingOverlay)) + const Offset(30, 15),
        const Offset(20, 10),
      );
      await t.pumpAndSettle();
      expect(overlay(t).drawingModel.encode(), isNot(ink));
      bar(t).onUndo!();
      await t.pumpAndSettle();
      expect(overlay(t).drawingModel.encode(), ink);
      toolbar.onClear!();
      await t.pumpAndSettle();
      expect(overlay(t).drawingModel.strokes, isEmpty);
      bar(t).onUndo!();
      await t.pumpAndSettle();
      expect(overlay(t).drawingModel.encode(), ink);
      bar(t).onBack();
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('word-save-choice-save')));
      await waitForWordSave(t);
      bar(t).onBack();
      await t.pumpAndSettle();
      expect(find.byType(DocumentEditorPage), findsNothing);
      await t.runAsync(() async {
        final bytes = await file.readAsBytes();
        expect(prepareDrawingDocument(bytes).ink, ink);
        final previews = DocxDocument(OoxmlPackage.open(bytes)).images;
        expect(previews.length, 1);
        final raster = image.decodePng(previews.single.bytes)!;
        expect(raster.getPixel(0, 0).a, 0);
        expect(raster.any((p) => p.a > 0 && p.r > p.g), isTrue);
      });
      await t.tap(find.text('Open'));
      await waitForWordEditor(t);
      expect(overlay(t).drawingModel.encode(), ink);
      expect(bar(t).hasUnsavedChanges, isFalse);
      expect(
        t
            .widget<WordEditorSurface>(find.byType(WordEditorSurface))
            .document
            .images,
        isEmpty,
      );
      bar(t).onModeChanged!('Draw');
      await t.pumpAndSettle();
      await draw(t);
      expect(overlay(t).drawingModel.strokes.length, 2);
      expect(bar(t).hasUnsavedChanges, isTrue);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final action in ['Discard', 'Save']) {
    testWidgets('$action preserves source on discard or failed save', (
      t,
    ) async {
      await open(t, store: action == 'Save' ? _FailingStore() : null);
      late Uint8List before;
      await t.runAsync(() async {
        before = await file.readAsBytes();
      });
      await draw(t);
      bar(t).onBack();
      await t.pumpAndSettle();
      await t.tap(
        find.byKey(ValueKey('word-save-choice-${action.toLowerCase()}')),
      );
      await waitForWordSave(t);
      if (action == 'Save') {
        expect(find.byType(DocumentEditorPage), findsOneWidget);
        expect(bar(t).hasUnsavedChanges, isTrue);
      } else {
        expect(bar(t).readOnly, isTrue);
        bar(t).onBack();
        await t.pumpAndSettle();
        expect(find.byType(DocumentEditorPage), findsNothing);
      }
      await t.runAsync(() async {
        expect(await file.readAsBytes(), before);
      });
      await t.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'Save as includes ink while the source stays unchanged and dirty',
    (t) async {
      await open(t);
      late Uint8List original;
      await t.runAsync(() async {
        original = await file.readAsBytes();
      });
      await draw(t);
      final ink = overlay(t).drawingModel.encode();
      bar(t).onMore();
      await t.pumpAndSettle();
      await t.tap(find.text('Save as'));
      await t.pump(const Duration(milliseconds: 250));
      await t.enterText(find.byType(TextField).last, 'Drawing copy');
      await t.tap(find.byKey(const ValueKey('word-save-as-confirm')));
      await waitForWordSave(t);
      expect(bar(t).hasUnsavedChanges, isTrue);
      await t.runAsync(() async {
        expect(await file.readAsBytes(), original);
        final copy = await File(
          '${root.path}/copies/Drawing copy.docx',
        ).readAsBytes();
        expect(prepareDrawingDocument(copy).ink, ink);
        expect(DocxDocument(OoxmlPackage.open(copy)).images.length, 1);
      });
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'scroll and resize move origins without changing stored strokes',
    (t) async {
      await open(t, longDocument: true);
      await draw(t);
      final ink = overlay(t).drawingModel.encode();
      final first = overlay(t).anchors.first;
      final embeddedLayer = find.descendant(
        of: find.byType(WordEditorSurface),
        matching: find.byType(WordDrawingLayer),
      );
      expect(embeddedLayer, findsOneWidget);
      expect(overlay(t).paintStoredInk, isFalse);
      Offset paintedInk() {
        final layer = t.widget<WordDrawingLayer>(embeddedLayer);
        return t.getTopLeft(embeddedLayer) +
            strokeViewportBounds(
              layer.model.strokes.first,
              layer.anchors,
            )!.topLeft;
      }

      final beforeInk = paintedInk();
      final beforeText = t.getTopLeft(find.byType(TextField).first);
      t.widget<WordDrawToolbar>(find.byType(WordDrawToolbar)).onToggleDraw();
      await t.pumpAndSettle();
      await t.dragFrom(
        t.getTopLeft(find.byType(WordDrawingOverlay)) + const Offset(60, 250),
        const Offset(0, -200),
      );
      await t.pumpAndSettle();
      expect(overlay(t).anchors.first.bounds.top, lessThan(first.bounds.top));
      expect(overlay(t).drawingModel.encode(), ink);
      final inkDelta = paintedInk() - beforeInk;
      final textDelta = t.getTopLeft(find.byType(TextField).first) - beforeText;
      expect(inkDelta.dy, closeTo(textDelta.dy, 0.1));
      expect(inkDelta.dy, lessThan(-50));
      t.view.physicalSize = const Size(600, 900);
      addTearDown(t.view.resetPhysicalSize);
      await t.pumpAndSettle();
      expect(overlay(t).anchors.first.scale, isNot(first.scale));
      expect(overlay(t).drawingModel.encode(), ink);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}

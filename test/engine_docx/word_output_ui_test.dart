import 'dart:io';
import 'dart:async';
import 'dart:typed_data';
import 'package:image/image.dart' as raster;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:xml/xml.dart';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/docx/src/drawing/docx_drawing_codec.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/screens/document_editor_page.dart';
import 'package:document_app/src/screens/word_editor_ui.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:document_app/src/services/word_output_service.dart';
import '../support/word_test_helpers.dart';

class _Output extends WordOutputService {
  final captures = <(WordOutputAction, Uint8List)>[];
  bool fail = false;
  Completer<void>? gate, entered;
  @override
  Future<bool> deliver({
    required WordOutputAction action,
    required Uint8List bytes,
    required String name,
    required DocxFileStore store,
  }) async {
    if (fail) throw const FileSystemException('Output failed');
    final uri = await store.export(bytes);
    final exported = await File.fromUri(uri).readAsBytes();
    captures.add((action, exported));
    const artifacts = String.fromEnvironment('WORD_OUTPUT_ARTIFACTS');
    if (artifacts.isNotEmpty) {
      await Directory(artifacts).create(recursive: true);
      final count = captures.where((c) => c.$1 == action).length;
      final suffix = count == 1 ? '' : '-$count';
      await File(
        '$artifacts/${action.name}$suffix.docx',
      ).writeAsBytes(exported);
    }
    entered?.complete();
    await gate?.future;
    return true;
  }
}

void main() {
  configureWordTestStorage();
  testWidgets(
    'Share and Download capture current embedded PNGs and editable vectors; source unchanged',
    (t) async {
      late Directory root;
      late File source;
      late Uint8List original;
      final output = _Output();
      await t.runAsync(() async {
        root = await Directory.systemTemp.createTemp('word-output-test-');
        final doc = DocxDocument(
          OoxmlPackage.open(
            LocalDocumentFactory.docx(text: 'Page one editable'),
          ),
        );
        doc.insertImage(
          Uint8List.fromList(
            raster.encodePng(
              raster.Image(width: 8, height: 4)
                ..setPixelRgb(0, 0, 250, 200, 10),
            ),
          ),
          24,
          24,
        );
        doc.insertTable(2, 2);
        doc.appendPlainText('Page two editable');
        doc.appendPlainText('Page three editable');
        doc.package.patchXml('word/document.xml', (xml) {
          for (final p in xml.descendants.whereType<XmlElement>().where(
            DocxDocument.isWordParagraph,
          )) {
            if (![
              'Page two editable',
              'Page three editable',
            ].contains(DocxDocument.paragraphText(p))) {
              continue;
            }
            p.children.insert(
              0,
              XmlElement(XmlName('pPr', p.name.prefix), [], [
                XmlElement(XmlName('pageBreakBefore', p.name.prefix)),
              ]),
            );
          }
        });
        original = doc.package.encode();
        source = File('${root.path}/source.docx');
        await source.writeAsBytes(original);
      });
      final router = GoRouter(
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
              item: FileItem(
                id: source.path,
                name: 'drawing.docx',
                type: DocumentFileType.docx,
                location: SandboxLocation(source.path),
                sizeBytes: original.length,
                modifiedAt: DateTime.now(),
              ),
              fileService: SandboxFileService(root: root),
              wordFileStore: DocxFileStore(
                exportDirectory: Directory('${root.path}/exports'),
              ),
              wordDraftStore: WordDraftStore(
                root: Directory('${root.path}/drafts'),
              ),
              wordOutput: output,
            ),
          ),
        ],
      );
      addTearDown(() async {
        router.dispose();
        await root.delete(recursive: true);
      });
      await t.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      );
      await t.tap(find.text('Open'));
      await waitForWordEditor(t);
      WordAppBar bar() => t.widget<WordAppBar>(find.byType(WordAppBar));
      WordDrawingOverlay overlay() =>
          t.widget<WordDrawingOverlay>(find.byType(WordDrawingOverlay));
      bar().onModeChanged!('Draw');
      await t.pumpAndSettle();
      final doc = t
          .widget<WordEditorSurface>(find.byType(WordEditorSurface))
          .document;
      final owners =
          ['Page one editable', 'Page two editable', 'Page three editable']
              .map(
                (text) => doc.paragraphs.indexed.firstWhere(
                  (p) => DocxDocument.paragraphText(p.$2) == text,
                ),
              )
              .toList();
      for (final entry in owners.indexed) {
        overlay().drawingModel.strokes.add(
          WordDrawingStroke(
            id: 'acceptance-${entry.$1}',
            paragraph: drawingParagraphId(entry.$2.$2, entry.$2.$1),
            points: [const Offset(30, 45), const Offset(145, 75)],
            color: [Colors.red, Colors.blue, Colors.green][entry.$1],
            strokeWidth: 4,
          ),
        );
      }
      overlay().onDrawingChanged();
      await t.pumpAndSettle();
      Future<void> invoke(String action) async {
        bar().onMore();
        await t.pumpAndSettle();
        t.widget<WordMoreMenu>(find.byType(WordMoreMenu)).onAction(action);
        await waitForWordSave(t);
      }

      await invoke('share');
      expect(output.captures.length, 1);
      final first = overlay().drawingModel.encode();
      overlay().drawingModel.strokes[1].points[0] += const Offset(50, 30);
      overlay().onDrawingChanged();
      await t.pumpAndSettle();
      await invoke('download');
      expect(output.captures.length, 2);
      expect(output.captures.map((c) => c.$1), [
        WordOutputAction.share,
        WordOutputAction.download,
      ]);
      expect(bar().hasUnsavedChanges, isTrue);
      await t.runAsync(() async {
        expect(await source.readAsBytes(), original);
        for (final capture in output.captures) {
          validateDocxBytes(capture.$2);
          final package = OoxmlPackage.open(capture.$2);
          final saved = DocxDocument(package);
          for (var i = 0; i < 3; i++) {
            final png = raster.decodePng(
              package.partBytes('word/media/document-app-ink-$i.png'),
            )!;
            expect(png.getPixel(0, 0).a, 0);
            expect(png.any((p) => p.a > 0), isTrue);
          }
          final drawings = package
              .readXml('word/document.xml')
              .findAllElements('wp:anchor');
          expect(drawings.length, 3);
          expect(
            package.readXml('[Content_Types].xml').toXmlString(),
            contains('image/png'),
          );
          expect(
            saved.images.length,
            4,
          ); // One original image + three embedded ink PNGs.
          expect(
            package
                .readXml('word/document.xml')
                .findAllElements('w:tbl')
                .length,
            1,
          );
          expect(saved.plainText, contains('Page three editable'));
          final restored = WordDrawingModel()
            ..restore(prepareDrawingDocument(capture.$2).ink!);
          expect(restored.strokes.map((s) => s.id), [
            'acceptance-0',
            'acceptance-1',
            'acceptance-2',
          ]);
        }
        expect(prepareDrawingDocument(output.captures.first.$2).ink, first);
        expect(
          prepareDrawingDocument(output.captures.last.$2).ink,
          overlay().drawingModel.encode(),
        );
        expect(
          OoxmlPackage.open(
            output.captures.first.$2,
          ).partBytes('word/media/document-app-ink-1.png'),
          isNot(
            OoxmlPackage.open(
              output.captures.last.$2,
            ).partBytes('word/media/document-app-ink-1.png'),
          ),
        );
      });
      final latest = overlay().drawingModel.encode();
      output.fail = true;
      await invoke('share');
      expect(overlay().drawingModel.encode(), latest);
      expect(bar().hasUnsavedChanges, isTrue);
      await t.runAsync(() async {
        expect(await source.readAsBytes(), original);
      });
      bar().onBack();
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('word-save-choice-discard')));
      await waitForWordSave(t);
      bar().onBack();
      await t.pumpAndSettle();
      await t.runAsync(() async {
        source = File('${root.path}/reopened.docx');
        original = output.captures.last.$2;
        await source.writeAsBytes(original);
      });
      await t.tap(find.text('Open'));
      await waitForWordEditor(t);
      expect(overlay().drawingModel.encode(), latest);
      expect(
        t
            .widget<WordEditorSurface>(find.byType(WordEditorSurface))
            .document
            .images
            .length,
        1,
      );
      expect(bar().hasUnsavedChanges, isFalse);
      bar().onModeChanged!('Draw');
      await t.pumpAndSettle();
      overlay().drawingModel.strokes[1].points[0] += const Offset(4, 4);
      overlay().onDrawingChanged();
      await t.pumpAndSettle();
      output.fail = false;
      output.gate = Completer<void>();
      output.entered = Completer<void>();
      bar().onMore();
      await t.pumpAndSettle();
      t.widget<WordMoreMenu>(find.byType(WordMoreMenu)).onAction('share');
      await t.runAsync(() async {
        while (!output.entered!.isCompleted) {
          await t.pump();
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      // The native sheet may remain open; newer input can still reach a draft.
      bar().onModeChanged!('Edit');
      await t.pump(const Duration(milliseconds: 300));
      await t.enterText(
        find.byType(TextField).first,
        'Page one editable newer',
      );
      await t.pump();
      final dynamic editorState = t.state(find.byType(DocumentEditorPage));
      await t.runAsync(() async {
        await editorState.wordSaveCoordinator.flushDraft().timeout(
          const Duration(seconds: 10),
        );
      });
      output.gate!.complete();
      await waitForWordSave(t);
      await t.runAsync(() async {
        expect(await source.readAsBytes(), original);
        final reopenedExport = DocxDocument(
          OoxmlPackage.open(output.captures.last.$2),
        );
        expect(reopenedExport.images.length, 4);
        expect(
          prepareDrawingDocument(output.captures.last.$2).ink,
          overlay().drawingModel.encode(),
        );
      });
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}

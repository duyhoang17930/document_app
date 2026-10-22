import 'dart:async';
import 'dart:io';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'dart:ui' as ui;
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';
import 'package:document_app/engines/docx/src/persistence/word_snapshot_builder.dart';
import 'package:document_app/src/screens/document_editor_page.dart';
import 'package:document_app/src/screens/word_editor_ui.dart';
import 'package:document_app/src/screens/word_search_sheet.dart';
import 'package:document_app/src/screens/word_pdf_progress_dialog.dart';
import 'package:document_app/src/services/word_print_service.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import '../support/word_test_helpers.dart';
import '../word_pdf/word_pdf_storage_test.dart' show testPdf;

class _Renderer extends WordPdfService {
  final snapshots = <List<int>>[];
  bool fail = false;
  late Uint8List output;
  @override
  Future<Uint8List> convert(
    Uint8List snapshot, {
    WordPdfCancellation? cancellation,
    WordPdfMetrics? onMetrics,
    WordPdfProgressCallback? onProgress,
  }) async {
    snapshots.add(List.of(snapshot));
    if (fail) throw StateError('renderFailure');
    return output;
  }
}

class _Store extends DocxFileStore {
  bool fail = false, failSnapshot = false;
  @override
  Future<Uint8List> snapshot(OoxmlPackage package) async {
    if (failSnapshot) {
      throw WordSnapshotFailure(
        'preservation',
        StateError('syntheticPreservationFailure'),
        '',
      );
    }
    return super.snapshot(package);
  }

  @override
  Future<void> write(Uri uri, Uint8List bytes) async {
    if (fail) throw const FileSystemException('syntheticWriteFailure');
    await super.write(uri, bytes);
  }
}

void main() {
  configureWordTestStorage();
  late Directory root;
  late File source;
  late _Renderer render;
  late _Store store;
  late GoRouter router;
  final capture = GlobalKey();
  Future<void> open(
    WidgetTester t, {
    String? mode,
    WordPrintService? print,
    Locale locale = const Locale('en'),
  }) async {
    render = _Renderer();
    store = _Store();
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    await t.runAsync(() async {
      await (FontLoader(
        'NotoSans',
      )..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      root = await Directory.systemTemp.createTemp('word-workspace-ui-');
      source = File('${root.path}/Report.docx');
      await source.writeAsBytes(
        LocalDocumentFactory.docx(text: 'Báo cáo Tiếng Việt – nội dung gốc'),
      );
      render.output = await testPdf('Print snapshot');
    });
    final item = FileItem(
      id: source.path,
      name: 'Report.docx',
      type: DocumentFileType.docx,
      location: SandboxLocation(source.path),
      sizeBytes: 0,
      modifiedAt: DateTime(2026),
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
            initialMode: mode,
            wordFileStore: store,
            wordPdf: render,
            wordPrint: print ?? const WordPrintService(),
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
    await t.pumpWidget(
      MaterialApp.router(
        locale: locale,
        routerConfig: router,
        theme: AppTheme.light().copyWith(
          textTheme: AppTheme.light().textTheme.apply(fontFamily: 'NotoSans'),
        ),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (_, child) => RepaintBoundary(key: capture, child: child),
      ),
    );
    await t.tap(find.text('Open'));
    await waitForWordEditor(t, edit: false);
  }

  WordAppBar bar(WidgetTester t) =>
      t.widget<WordAppBar>(find.byType(WordAppBar));
  TextField field(WidgetTester t) =>
      t.widget<TextField>(find.byType(TextField).first);
  Future<void> screenshot(WidgetTester t, String name) async {
    await t.pumpAndSettle();
    await t.runAsync(() async {
      final image =
          await (capture.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary)
              .toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final directory = Directory('/tmp/word-ui-ux');
      await directory.create(recursive: true);
      await File(
        '${directory.path}/$name.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<void> waitUntil(WidgetTester t, bool Function() ready) async {
    await t.runAsync(() async {
      final end = DateTime.now().add(const Duration(seconds: 45));
      while (!ready() && DateTime.now().isBefore(end)) {
        await t.pump();
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    expect(ready(), isTrue);
    await t.pumpAndSettle();
  }

  testWidgets(
    'default View blocks edits; Edit/Done keeps surface and saves current content',
    (t) async {
      await open(t);
      expect(bar(t).readOnly, isTrue);
      expect(field(t).readOnly, isTrue);
      expect(field(t).showCursor, isFalse);
      expect(bar(t).hasUnsavedChanges, isFalse);
      expect(find.byType(WordEditToolbar), findsNothing);
      await screenshot(t, 'view');
      final readXml = t
          .widget<WordEditorSurface>(find.byType(WordEditorSurface))
          .document
          .documentXml;
      bar(t).onSearch!();
      await t.pumpAndSettle();
      final search = find.byType(WordSearchSheet);
      await t.enterText(
        find.descendant(of: search, matching: find.byType(TextField)),
        'Việt',
      );
      await t.tap(
        find.descendant(
          of: search,
          matching: find.byTooltip('Find in document'),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('1 / 1'), findsOneWidget);
      await t.tap(
        find.descendant(of: search, matching: find.byTooltip('Close')),
      );
      await t.pumpAndSettle();
      expect(
        t
            .widget<WordEditorSurface>(find.byType(WordEditorSurface))
            .document
            .documentXml,
        readXml,
      );
      expect(bar(t).hasUnsavedChanges, isFalse);

      final surface = t.state(find.byType(WordEditorSurface));
      final original = t
          .widget<WordEditorSurface>(find.byType(WordEditorSurface))
          .document
          .documentXml;
      await t.tap(find.byType(TextField).first);
      await t.pump();
      expect(t.testTextInput.isVisible, isFalse);
      expect(
        t
            .widget<WordEditorSurface>(find.byType(WordEditorSurface))
            .document
            .documentXml,
        original,
      );
      await t.tap(find.byKey(const ValueKey('word-action-1')));
      await t.pumpAndSettle();
      expect(bar(t).readOnly, isFalse);
      expect(field(t).readOnly, isFalse);
      expect(
        identical(surface, t.state(find.byType(WordEditorSurface))),
        isTrue,
      );
      final oldTools = t.widget<WordEditToolbar>(find.byType(WordEditToolbar));
      await t.enterText(find.byType(TextField).first, 'Nội dung mới chưa lưu');
      await t.pump();
      await screenshot(t, 'edit');
      bar(t).onDone!();
      await waitUntil(t, () => bar(t).readOnly);
      expect(bar(t).readOnly, isTrue);
      expect(
        identical(surface, t.state(find.byType(WordEditorSurface))),
        isTrue,
      );
      await t.runAsync(() async {
        expect(
          DocxDocument(OoxmlPackage.open(await source.readAsBytes())).plainText,
          contains('Nội dung mới chưa lưu'),
        );
      });
      await t.tap(find.byKey(const ValueKey('word-action-1')));
      await t.pumpAndSettle();
      final before = t
          .widget<WordEditorSurface>(find.byType(WordEditorSurface))
          .document
          .documentXml;
      oldTools.onToggleBold();
      await t.pump();
      expect(
        t
            .widget<WordEditorSurface>(find.byType(WordEditorSurface))
            .document
            .documentXml,
        before,
      );
    },
  );
  testWidgets(
    'Done save failure retains edits/mode; native print cancel uses edited snapshot and keeps dirty',
    (t) async {
      final native = Completer<bool>();
      var printCalls = 0;
      await open(
        t,
        mode: 'Edit',
        print: WordPrintService(
          layout: (callback, name, format) async {
            printCalls++;
            expect(await callback(format), isNotEmpty);
            return native.future;
          },
        ),
      );
      await t.enterText(find.byType(TextField).first, 'Edited before print');
      await t.pump();
      store.fail = true;
      bar(t).onDone!();
      await waitUntil(t, () {
        final dynamic state = t.state(find.byType(DocumentEditorPage));
        return state.wordSaveCoordinator.lastError != null && !bar(t).isSaving;
      });
      expect(bar(t).readOnly, isFalse);
      expect(bar(t).hasUnsavedChanges, isTrue);
      await t.tap(find.byKey(const ValueKey('word-action-2')));
      await t.runAsync(() async {
        final until = DateTime.now().add(const Duration(seconds: 30));
        while (printCalls == 0 && DateTime.now().isBefore(until)) {
          await t.pump();
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      expect(printCalls, 1);
      expect(
        DocxDocument(
          OoxmlPackage.open(Uint8List.fromList(render.snapshots.single)),
        ).plainText,
        contains('Edited before print'),
      );
      expect(bar(t).hasUnsavedChanges, isTrue);
      native.complete(false);
      await t.pumpAndSettle();
      expect(find.text('Printing cancelled'), findsOneWidget);
      expect(field(t).controller!.text, 'Edited before print');
      expect(bar(t).readOnly, isFalse);
      store.fail = false;
      bar(t).onSave!();
      await waitForWordSave(t);
      expect(bar(t).hasUnsavedChanges, isFalse);
    },
  );
  testWidgets(
    'print renderer failure releases queue; retry prints the unchanged source snapshot',
    (t) async {
      var requests = 0;
      await open(
        t,
        print: WordPrintService(
          layout: (_, _, _) async {
            requests++;
            return false;
          },
        ),
      );
      render.fail = true;
      await t.tap(find.byKey(const ValueKey('word-action-2')));
      await waitUntil(t, () => find.text('Try again').evaluate().isNotEmpty);
      expect(requests, 0);
      expect(bar(t).readOnly, isTrue);
      expect(bar(t).hasUnsavedChanges, isFalse);
      final dynamic editor = t.state(find.byType(DocumentEditorPage));
      expect(editor.wordSaveCoordinator.busy, isFalse);
      await t.tap(find.text('Close'));
      await t.pumpAndSettle();
      render.fail = false;
      await t.tap(find.byKey(const ValueKey('word-action-2')));
      await waitUntil(t, () => requests == 1);
      expect(find.byType(WordPdfProgressDialog<Object>), findsNothing);
      expect(bar(t).readOnly, isTrue);
      expect(bar(t).hasUnsavedChanges, isFalse);
      expect(render.snapshots.length, 2);
      expect(
        DocxDocument(
          OoxmlPackage.open(Uint8List.fromList(render.snapshots.last)),
        ).plainText,
        contains('Báo cáo Tiếng Việt'),
      );
    },
  );
  testWidgets(
    'native Vietnamese composition survives Done without saving incomplete input',
    (t) async {
      await open(t, mode: 'Edit');
      await t.showKeyboard(find.byType(TextField).first);
      t.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'Tiếng Việt',
          selection: TextSelection.collapsed(offset: 10),
          composing: TextRange(start: 6, end: 10),
        ),
      );
      await t.pump();
      bar(t).onDone!();
      await t.pumpAndSettle();
      expect(bar(t).readOnly, isFalse);
      expect(field(t).controller!.value.composing.isCollapsed, isFalse);
      expect(
        find.text('Could not switch modes. Finish typing and try again.'),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'preservation failure never prints the old source and retains editable content',
    (t) async {
      var nativeCalls = 0;
      await open(
        t,
        mode: 'Edit',
        print: WordPrintService(
          layout: (_, _, _) async {
            nativeCalls++;
            return false;
          },
        ),
      );
      await t.enterText(
        find.byType(TextField).first,
        'Current changes retained',
      );
      await t.pump();
      store.failSnapshot = true;
      await t.tap(find.byKey(const ValueKey('word-action-2')));
      await waitUntil(
        t,
        () => find.text('Failed step: preservation.').evaluate().isNotEmpty,
      );
      expect(nativeCalls, 0);
      expect(render.snapshots, isEmpty);
      expect(field(t).controller!.text, 'Current changes retained');
      expect(bar(t).readOnly, isFalse);
      await t.runAsync(() async {
        expect(
          DocxDocument(OoxmlPackage.open(await source.readAsBytes())).plainText,
          contains('Báo cáo Tiếng Việt'),
        );
      });
      await t.tap(find.text('Close'));
      await t.pumpAndSettle();
      store.failSnapshot = false;
      bar(t).onSave!();
      await waitForWordSave(t);
      expect(bar(t).hasUnsavedChanges, isFalse);
    },
  );

  testWidgets('Vietnamese integrated View/Edit screenshots', (t) async {
    await open(t, locale: const Locale('vi'));
    await screenshot(t, 'view-vi');
    await t.tap(find.byKey(const ValueKey('word-action-1')));
    await t.pumpAndSettle();
    await screenshot(t, 'edit-vi');
    expect(bar(t).readOnly, isFalse);
    expect(bar(t).hasUnsavedChanges, isFalse);
  });
}

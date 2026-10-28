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
import 'package:document_app/src/screens/word_draw_settings.dart';
import 'package:document_app/src/screens/word_page_rail.dart';
import 'package:document_app/src/screens/word_pdf_progress_dialog.dart';
import 'package:document_app/src/screens/word_print_sheet.dart';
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
  Completer<void>? pending;
  late Uint8List output;
  @override
  Future<Uint8List> convert(
    Uint8List snapshot, {
    WordPdfCancellation? cancellation,
    WordPdfMetrics? onMetrics,
    WordPdfCorrelationCallback? onCorrelationId,
    WordPdfProgressCallback? onProgress,
  }) async {
    snapshots.add(List.of(snapshot));
    await pending?.future;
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
    String text = 'Báo cáo Tiếng Việt – nội dung gốc',
  }) async {
    render = _Renderer();
    store = _Store();
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    await t.runAsync(() async {
      await (FontLoader(AppTypography.textFamily)
            ..addFont(
              rootBundle.load('assets/fonts/sf_pro/SF-Pro-Text-Regular.otf'),
            )
            ..addFont(
              rootBundle.load('assets/fonts/sf_pro/SF-Pro-Text-Semibold.otf'),
            ))
          .load();
      await (FontLoader('SFProText')..addFont(
            rootBundle.load('assets/fonts/sf_pro/SF-Pro-Text-Regular.otf'),
          ))
          .load();
      await (FontLoader(
        'NotoSans',
      )..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      root = await Directory.systemTemp.createTemp('word-workspace-ui-');
      source = File('${root.path}/Report.docx');
      await source.writeAsBytes(LocalDocumentFactory.docx(text: text));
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
            fileService: SandboxFileService(root: root),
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
  Future<void> printFromMenu(WidgetTester t) async {
    bar(t).onMore();
    await t.pumpAndSettle();
    t.widget<WordMoreMenu>(find.byType(WordMoreMenu)).onAction('print');
    await t.pump();
  }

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

  Future<void> submitPrintOptions(WidgetTester t) async {
    await waitUntil(
      t,
      () => find
          .byKey(const ValueKey('word-print-printer'))
          .evaluate()
          .isNotEmpty,
    );
    await t.tap(find.byKey(const ValueKey('word-print-printer')));
    await t.pump();
    await waitUntil(
      t,
      () => find
          .byKey(const ValueKey('word-print-system-printer'))
          .evaluate()
          .isNotEmpty,
    );
    await t.tap(find.byKey(const ValueKey('word-print-system-printer')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('word-print-submit')));
    await t.pump();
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
      await t.pump(const Duration(milliseconds: 200));
      await t.pumpAndSettle();
      expect(
        t
            .widget<Semantics>(
              find.byKey(const ValueKey('word-search-results')),
            )
            .properties
            .label,
        '1 / 1',
      );
      expect(find.byType(BottomSheet), findsNothing);
      expect(
        t.getTopLeft(search).dy,
        lessThan(t.getTopLeft(find.byType(WordEditorSurface)).dy),
      );
      await t.tap(find.byKey(const ValueKey('word-search-done')));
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
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('word-save-choice-save')));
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
            expectSync(await callback(format), isNotEmpty);
            return native.future;
          },
        ),
      );
      await t.enterText(find.byType(TextField).first, 'Edited before print');
      await t.pump();
      store.fail = true;
      bar(t).onDone!();
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('word-save-choice-save')));
      await waitUntil(t, () {
        final dynamic state = t.state(find.byType(DocumentEditorPage));
        return state.wordSaveCoordinator.lastError != null && !bar(t).isSaving;
      });
      expect(bar(t).readOnly, isFalse);
      expect(bar(t).hasUnsavedChanges, isTrue);
      await printFromMenu(t);
      await submitPrintOptions(t);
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
      await t.runAsync(() async {
        native.complete(false);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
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
    'Print opens options directly; closing preparation never exports or prints',
    (t) async {
      var requests = 0;
      await open(
        t,
        print: WordPrintService(
          layout: (_, _, _) async {
            requests++;
            return true;
          },
        ),
      );
      final pending = Completer<void>();
      render.pending = pending;
      final original = await t.runAsync(source.readAsBytes);
      await printFromMenu(t);
      await t.runAsync(() async {
        final until = DateTime.now().add(const Duration(seconds: 30));
        while (render.snapshots.isEmpty && DateTime.now().isBefore(until)) {
          await t.pump();
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      expect(render.snapshots, hasLength(1));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Preparing print preview…'), findsOneWidget);
      expect(find.byType(WordPrintSheet), findsOneWidget);
      expect(find.byType(WordPdfProgressDialog<Object>), findsNothing);
      await t.tap(find.byTooltip('Close'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byType(WordPrintSheet), findsNothing);
      await t.runAsync(() async {
        pending.complete();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(await source.readAsBytes(), original);
        expect(
          await root
              .list(recursive: true)
              .where((f) => f.path.endsWith('.pdf'))
              .toList(),
          isEmpty,
        );
      });
      await t.pumpAndSettle();
      expect(requests, 0);
      expect(find.byType(WordPrintSheet), findsNothing);
      expect(bar(t).readOnly, isTrue);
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
      await printFromMenu(t);
      await waitUntil(t, () => find.text('Try again').evaluate().isNotEmpty);
      expect(requests, 0);
      expect(bar(t).readOnly, isTrue);
      expect(bar(t).hasUnsavedChanges, isFalse);
      final dynamic editor = t.state(find.byType(DocumentEditorPage));
      expect(editor.wordSaveCoordinator.busy, isFalse);
      render.fail = false;
      await t.tap(find.text('Try again'));
      await t.pump();
      await submitPrintOptions(t);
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
      await printFromMenu(t);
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
      await t.tap(find.byTooltip('Close'));
      await t.pumpAndSettle();
      store.failSnapshot = false;
      bar(t).onSave!();
      await waitForWordSave(t);
      expect(bar(t).hasUnsavedChanges, isFalse);
    },
  );

  testWidgets(
    'finished editing and fullscreen remain read-only and hide keyboard',
    (t) async {
      await open(t, mode: 'Edit');
      await t.enterText(
        find.byType(TextField).first,
        'Unsaved fullscreen content',
      );
      await t.pump();
      expect(t.testTextInput.isVisible, isTrue);
      final surface = t.state(find.byType(WordEditorSurface));
      t.testTextInput.hide();
      await t.pumpAndSettle();
      bar(t).onDone!();
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('word-save-choice-save')));
      await waitUntil(t, () => bar(t).readOnly);
      t.widget<WordActionBar>(find.byType(WordActionBar)).onFullScreen?.call();
      await t.pumpAndSettle();
      expect(find.byType(WordAppBar), findsNothing);
      expect(find.byType(WordEditToolbar), findsNothing);
      expect(field(t).readOnly, isTrue);
      expect(field(t).canRequestFocus, isFalse);
      await t.tap(find.byType(TextField).first);
      await t.pumpAndSettle();
      expect(t.testTextInput.isVisible, isFalse);
      expect(field(t).controller!.text, 'Unsaved fullscreen content');
      expect(
        identical(surface, t.state(find.byType(WordEditorSurface))),
        isTrue,
      );
      await t.tap(find.byKey(const ValueKey('word-exit-fullscreen')));
      await t.pumpAndSettle();
      expect(bar(t).readOnly, isTrue);
      expect(bar(t).hasUnsavedChanges, isFalse);
      await t.tap(find.byType(TextField).first);
      await t.pump();
      expect(t.testTextInput.isVisible, isFalse);
      await t.tap(find.byKey(const ValueKey('word-action-1')));
      await t.pumpAndSettle();
      await t.tap(find.byType(TextField).first);
      await t.pump();
      expect(field(t).readOnly, isFalse);
      expect(t.testTextInput.isVisible, isTrue);
    },
  );

  testWidgets('preview counter opens page rail and close restores preview', (
    t,
  ) async {
    await open(
      t,
      locale: const Locale('vi'),
      text: List.generate(
        160,
        (i) => 'Nội dung tài liệu dòng ${i + 1}',
      ).join('\n'),
    );
    final indicator = find.byKey(const ValueKey('word-page-indicator'));
    final surface = t.state(find.byType(WordEditorSurface));
    final fullWidth = t.getSize(find.byType(WordEditorSurface)).width;
    expect(indicator, findsOneWidget);
    await t.tap(indicator);
    await t.pumpAndSettle();
    expect(indicator, findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    final rail = t.widget<WordPageRail>(find.byType(WordPageRail));
    expect(rail.total, greaterThan(1));
    expect(rail.current, 1);
    expect(t.getSize(find.byKey(const ValueKey('word-page-rail'))).width, 60);
    expect(t.getSize(find.byType(WordEditorSurface)).width, fullWidth - 60);
    expect(identical(surface, t.state(find.byType(WordEditorSurface))), isTrue);
    expect(field(t).readOnly, isTrue);
    expect(t.testTextInput.isVisible, isFalse);
    await screenshot(t, 'preview-pages-vi');
    await t.tap(find.byKey(const ValueKey('word-page-tile-2')));
    await t.pumpAndSettle();
    expect(t.widget<WordPageRail>(find.byType(WordPageRail)).current, 2);
    await t.tap(find.byKey(const ValueKey('word-page-rail-close')));
    await t.pumpAndSettle();
    expect(find.byType(WordPageRail), findsNothing);
    expect(indicator, findsOneWidget);
    expect(find.textContaining('2 trong số'), findsOneWidget);
    expect(t.getSize(find.byType(WordEditorSurface)).width, fullWidth);
    expect(bar(t).hasUnsavedChanges, isFalse);
    expect(t.testTextInput.isVisible, isFalse);
  });

  testWidgets(
    'Done prompts before saving; cancel keeps editing and Discard restores saved content',
    (t) async {
      await open(t, mode: 'Edit', locale: const Locale('vi'));
      late List<int> original;
      await t.runAsync(() async {
        original = await source.readAsBytes();
      });
      await t.enterText(find.byType(TextField).first, 'Nội dung sẽ bỏ đi');
      await t.pump();
      bar(t).onDone!();
      await t.pumpAndSettle();
      final prompt = find.byKey(const ValueKey('word-save-changes-dialog'));
      expect(prompt, findsOneWidget);
      expect(find.text('Document has been modified!'), findsOneWidget);
      expect(find.text('Discard'), findsOneWidget);
      expect(t.testTextInput.isVisible, isFalse);
      await t.runAsync(() async {
        expect(await source.readAsBytes(), original);
      });
      await screenshot(t, 'save-changes-vi');
      await t.tapAt(const Offset(16, 140));
      await t.pumpAndSettle();
      expect(prompt, findsNothing);
      expect(bar(t).readOnly, isFalse);
      expect(bar(t).hasUnsavedChanges, isTrue);
      expect(field(t).controller!.text, 'Nội dung sẽ bỏ đi');
      bar(t).onDone!();
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('word-save-choice-discard')));
      await waitUntil(
        t,
        () =>
            find.byType(WordAppBar).evaluate().isNotEmpty &&
            bar(t).readOnly &&
            find.byType(WordEditorSurface).evaluate().isNotEmpty,
      );
      await t.pumpAndSettle();
      expect(field(t).controller!.text, contains('nội dung gốc'));
      expect(bar(t).hasUnsavedChanges, isFalse);
      expect(t.testTextInput.isVisible, isFalse);
      await t.runAsync(() async {
        expect(await source.readAsBytes(), original);
      });
    },
  );

  testWidgets('Done without changes returns to Preview without a save prompt', (
    t,
  ) async {
    await open(t, mode: 'Edit');
    bar(t).onDone!();
    await t.pumpAndSettle();
    expect(bar(t).readOnly, isTrue);
    expect(
      find.byKey(const ValueKey('word-save-changes-dialog')),
      findsNothing,
    );
    expect(bar(t).hasUnsavedChanges, isFalse);
  });

  testWidgets('Vietnamese search toolbar keeps the document visible', (
    t,
  ) async {
    await open(t, locale: const Locale('vi'));
    final surface = t.state(find.byType(WordEditorSurface));
    bar(t).onSearch!();
    await t.pumpAndSettle();
    expect(find.text('Hoàn thành'), findsOneWidget);
    final searchInput = find.byKey(const ValueKey('word-search-input'));
    final editable = t.widget<EditableText>(
      find.descendant(of: searchInput, matching: find.byType(EditableText)),
    );
    expect(editable.focusNode.hasFocus, isTrue);
    expect(t.testTextInput.isVisible, isTrue);
    expect(find.byType(WordAppBar), findsNothing);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(WordActionBar), findsOneWidget);
    expect(find.byKey(const ValueKey('word-page-indicator')), findsNothing);
    await t.enterText(find.byKey(const ValueKey('word-search-input')), 'Việt');
    await t.pump(const Duration(milliseconds: 200));
    await t.pumpAndSettle();
    await screenshot(t, 'search-vi');
    expect(identical(surface, t.state(find.byType(WordEditorSurface))), isTrue);
    await t.tap(find.byKey(const ValueKey('word-search-done')));
    await t.pumpAndSettle();
    expect(find.byType(WordSearchSheet), findsNothing);
    expect(find.byType(WordAppBar), findsOneWidget);
    expect(bar(t).hasUnsavedChanges, isFalse);
    expect(t.testTextInput.isVisible, isFalse);
  });

  testWidgets('Vietnamese integrated View/Edit screenshots', (t) async {
    await open(t, locale: const Locale('vi'));
    await screenshot(t, 'view-vi');
    expect(find.text('Xem trước'), findsOneWidget);
    expect(find.text('Toàn màn hình'), findsOneWidget);
    expect(find.byKey(const ValueKey('word-page-indicator')), findsOneWidget);
    final surface = t.state(find.byType(WordEditorSurface));
    await t.tap(find.byKey(const ValueKey('word-action-fullscreen')));
    await t.pumpAndSettle();
    expect(find.byType(WordAppBar), findsNothing);
    expect(find.byType(WordActionBar), findsNothing);
    expect(identical(surface, t.state(find.byType(WordEditorSurface))), isTrue);
    expect(field(t).readOnly, isTrue);
    await t.tap(find.byKey(const ValueKey('word-exit-fullscreen')));
    await t.pumpAndSettle();
    expect(bar(t).readOnly, isTrue);
    bar(t).onMore();
    await t.pumpAndSettle();
    expect(find.byType(WordMoreMenu), findsOneWidget);
    expect(find.text('Chia sẻ'), findsOneWidget);
    expect(find.text('Tải xuống DOCX'), findsNothing);
    await screenshot(t, 'view-menu-vi');
    await t.tapAt(const Offset(20, 600));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('word-action-1')));
    await t.pumpAndSettle();
    await screenshot(t, 'edit-vi');
    expect(bar(t).readOnly, isFalse);
    expect(bar(t).hasUnsavedChanges, isFalse);
    final toolbarTop = t.getTopLeft(find.byType(WordEditToolbar)).dy;
    expect(
      toolbarTop,
      lessThan(t.getTopLeft(find.byType(WordEditorSurface)).dy),
    );
    expect(find.byType(WordActionBar), findsNothing);
    await t.tap(find.byKey(const ValueKey('word-mode-selector')));
    await t.pumpAndSettle();
    await screenshot(t, 'edit-modes-vi');
    expect(find.byKey(const ValueKey('word-group-Paragraph')), findsNothing);
    await t.tap(find.byKey(const ValueKey('word-group-Insert')));
    await t.pumpAndSettle();
    await screenshot(t, 'edit-insert-vi');
    bar(t).onToggleFit();
    await t.pumpAndSettle();
    expect(find.byType(WordPageRail), findsOneWidget);
    await screenshot(t, 'edit-pages-vi');
    await t.tap(find.byKey(const ValueKey('word-page-tile-1')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('word-page-rail-close')));
    await t.pumpAndSettle();
    bar(t).onModeChanged!('Draw');
    await t.pumpAndSettle();
    t.widget<WordDrawToolbar>(find.byType(WordDrawToolbar)).onToggleDraw();
    await t.pumpAndSettle();
    await screenshot(t, 'edit-draw-off-vi');
    t.widget<WordDrawToolbar>(find.byType(WordDrawToolbar)).onToggleDraw();
    await t.pumpAndSettle();
    t.widget<WordDrawToolbar>(find.byType(WordDrawToolbar)).onThicknessTap();
    await t.pumpAndSettle();
    expect(find.byType(WordDrawSettings), findsOneWidget);
    t.widget<Slider>(find.byKey(const ValueKey('word-draw-width'))).onChanged!(
      6,
    );
    await t.pumpAndSettle();
    expect(find.text('6 pt'), findsOneWidget);
    expect(
      t.widget<WordDrawToolbar>(find.byType(WordDrawToolbar)).strokeWidth,
      6,
    );
    await screenshot(t, 'edit-draw-settings-vi');
    await t.tapAt(const Offset(20, 100));
    await t.pumpAndSettle();
    bar(t).onModeChanged!('Review');
    await t.pumpAndSettle();
    await screenshot(t, 'edit-review-vi');
    await t.drag(find.byType(WordReviewToolbar), const Offset(-250, 0));
    await t.pumpAndSettle();
    await screenshot(t, 'edit-review-scrolled-vi');
    expect(t.takeException(), isNull);
  });
}

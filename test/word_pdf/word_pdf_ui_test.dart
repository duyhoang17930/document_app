import 'package:document_app/src/l10n/word_localizations.dart';
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/docx/src/drawing/docx_drawing_codec.dart';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/screens/document_editor_page.dart';
import 'package:document_app/src/screens/word_editor_ui.dart';
import 'package:document_app/src/screens/word_pdf_conversion_page.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_service.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_publisher.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import '../support/word_test_helpers.dart';
import 'word_pdf_storage_test.dart' show testPdf;

class _Pdf extends WordPdfService {
  late Uint8List output;
  bool fail = false;
  Completer<void>? gate;
  final snapshots = <Uint8List>[];
  WordPdfProgressCallback? report;
  @override
  Future<Uint8List> convert(
    Uint8List snapshot, {
    WordPdfCancellation? cancellation,
    WordPdfMetrics? onMetrics,
    WordPdfCorrelationCallback? onCorrelationId,
    WordPdfProgressCallback? onProgress,
  }) async {
    report = onProgress;
    snapshots.add(Uint8List.fromList(snapshot));
    if (gate != null) {
      await Future.any([gate!.future, cancellation!.whenCancelled]);
    }
    cancellation?.check();
    if (fail) throw StateError('Render failed');
    return output;
  }
}

class _Publish extends WordPdfPublisher {
  final names = <String>[];
  Completer<void>? gate;
  bool fail = false;
  @override
  Future<FileItem> save(
    Uint8List bytes,
    String name,
    WordPdfCancellation cancel,
  ) async {
    if (gate != null) {
      await gate!.future;
    }
    cancel.check();
    if (fail) throw StateError('write failed');
    names.add(name);
    return FileItem(
      id: name,
      name: name,
      type: DocumentFileType.pdf,
      location: const MissingLocation('synthetic'),
      sizeBytes: bytes.length,
      modifiedAt: DateTime(2026),
    );
  }
}

Future<void> wait(WidgetTester t, bool Function() ready) async {
  await t.runAsync(() async {
    final deadline = DateTime.now().add(const Duration(seconds: 20));
    while (!ready() && DateTime.now().isBefore(deadline)) {
      await t.pump();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  });
  expect(ready(), isTrue);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late File source;
  late GoRouter router;
  late _Pdf pdf;
  late _Publish publisher;
  late Uint8List original;
  final previewKey = GlobalKey();
  Future<void> open(
    WidgetTester t, {
    Locale locale = const Locale('en'),
    Brightness brightness = Brightness.light,
  }) async {
    pdf = _Pdf();
    publisher = _Publish();
    await t.runAsync(() async {
      root = await Directory.systemTemp.createTemp('word-pdf-ui-');
      original = LocalDocumentFactory.docx(text: 'Original');
      source = File('${root.path}/source.docx');
      await source.writeAsBytes(original);
      pdf.output = await testPdf('PDF result');
    });
    final item = FileItem(
      id: source.path,
      name: 'Báo cáo.docx',
      type: DocumentFileType.docx,
      location: SandboxLocation(source.path),
      sizeBytes: original.length,
      modifiedAt: DateTime(2026),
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
            wordPdf: pdf,
            wordPdfPublisher: publisher,
            wordDraftStore: WordDraftStore(
              root: Directory('${root.path}/drafts'),
            ),
          ),
        ),
        GoRoute(
          path: '/result',
          builder: (_, _) => const Scaffold(body: Text('PDF RESULT')),
        ),
      ],
    );
    addTearDown(() async {
      router.dispose();
      await root.delete(recursive: true);
    });
    await t.pumpWidget(
      RepaintBoundary(
        key: previewKey,
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          routerConfig: router,
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: ThemeData(
            fontFamily: 'NotoSans',
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF1D4ED8),
              brightness: brightness,
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open'));
    await waitForWordEditor(t);
  }

  WordAppBar bar(WidgetTester t) =>
      t.widget<WordAppBar>(find.byType(WordAppBar, skipOffstage: false));
  Future<void> openCheck(WidgetTester t) async {
    bar(t).onMore();
    await t.pumpAndSettle();
    await t.tap(
      find.text(
        WordLocalizations.of(
          t.element(find.byType(WordMoreMenu)),
        ).wordConvertToPdf,
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 350));
    await wait(t, () {
      final button = find.byKey(const ValueKey('word-pdf-confirm-convert'));
      return button.evaluate().isNotEmpty &&
          t.widget<FilledButton>(button).onPressed != null;
    });
    await t.pumpAndSettle();
  }

  Future<void> capture(WidgetTester t, String name) async {
    await t.pump();
    await t.runAsync(() async {
      final boundary =
          previewKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final directory = Directory('/tmp/word-pdf-progress-preview');
      await directory.create(recursive: true);
      await File(
        '${directory.path}/$name.png',
      ).writeAsBytes(data!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<void> convert(WidgetTester t, {String? previewName}) async {
    final previous = pdf.snapshots.length;
    await openCheck(t);
    expect(pdf.snapshots, hasLength(previous));
    expect(find.byType(Dialog), findsNothing);
    expect(
      t.widget<WordEditorSurface>(find.byType(WordEditorSurface)).readOnly,
      isTrue,
    );
    if (previewName != null) await capture(t, previewName);
    await t.tap(find.byKey(const ValueKey('word-pdf-confirm-convert')));
    await t.pump();
  }

  testWidgets('back from document check does not convert or publish a PDF', (
    t,
  ) async {
    await open(t);
    await openCheck(t);
    expect(pdf.snapshots, isEmpty);
    expect(publisher.names, isEmpty);
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    expect(find.byType(WordPdfConversionPage<Object>), findsNothing);
    expect(pdf.snapshots, isEmpty);
    expect(publisher.names, isEmpty);
    expect(bar(t).readOnly, isFalse);
  });

  testWidgets(
    'unsaved text and ink are exported without saving source, dirty state, selection or history',
    (t) async {
      await open(t);
      final field = find.byType(TextField).first;
      await t.enterText(field, 'Chữ mới chưa Save');
      await t.pump();
      final controller = t.widget<TextField>(field).controller!;
      final selection = controller.selection;
      final overlay = t.widget<WordDrawingOverlay>(
        find.byType(WordDrawingOverlay),
      );
      overlay.drawingModel.strokes.add(
        WordDrawingStroke(
          paragraph: overlay.anchors.first.id,
          points: const [Offset(10, 10), Offset(80, 30)],
          color: Colors.red,
          strokeWidth: 4,
        ),
      );
      overlay.onDrawingChanged();
      await t.pump();
      expect(bar(t).hasUnsavedChanges, isTrue);
      expect(bar(t).canUndo, isTrue);
      await convert(t);
      await wait(t, () => find.text('PDF RESULT').evaluate().isNotEmpty);
      expect(publisher.names, ['Báo cáo.pdf']);
      expect(pdf.snapshots, hasLength(1));
      final exported = DocxDocument(OoxmlPackage.open(pdf.snapshots.single));
      expect(exported.plainText, contains('Chữ mới chưa Save'));
      expect(
        prepareDrawingDocument(pdf.snapshots.single).ink,
        contains('strokes'),
      );
      expect(exported.images, isNotEmpty);
      await t.runAsync(() async {
        expect(await source.readAsBytes(), original);
      });
      router.pop();
      await t.pumpAndSettle();
      expect(bar(t).hasUnsavedChanges, isTrue);
      expect(bar(t).canUndo, isTrue);
      expect(controller.selection, selection);
      expect(controller.text, 'Chữ mới chưa Save');
    },
  );
  testWidgets(
    'render failure, cancel and retry keep Word changes and publish only a complete result',
    (t) async {
      await open(t);
      await t.enterText(find.byType(TextField).first, 'Still unsaved');
      await t.pump();
      pdf.fail = true;
      await convert(t);
      await wait(
        t,
        () => find.text('Could not convert to PDF').evaluate().isNotEmpty,
      );
      expect(publisher.names, isEmpty);
      expect(bar(t).hasUnsavedChanges, isTrue);
      pdf.fail = false;
      pdf.gate = Completer<void>();
      await t.tap(find.text('Try again'));
      await t.pump();
      await wait(t, () => pdf.snapshots.length == 2);
      await t.tap(find.text('Cancel conversion'));
      await t.pump();
      await wait(
        t,
        () => find
            .byKey(const ValueKey('word-pdf-converting'))
            .evaluate()
            .isEmpty,
      );
      expect(publisher.names, isEmpty);
      expect(bar(t).hasUnsavedChanges, isTrue);
      await t.runAsync(() async {
        expect(await source.readAsBytes(), original);
      });
      pdf.gate = null;
      await convert(t);
      await wait(t, () => find.text('PDF RESULT').evaluate().isNotEmpty);
      expect(publisher.names, hasLength(1));
    },
  );

  testWidgets(
    'storage failure stays on conversion screen; retry uses the reviewed snapshot and preserves source',
    (t) async {
      await open(t);
      await t.enterText(find.byType(TextField).first, 'Unsaved source');
      await t.pump();
      publisher.fail = true;
      await convert(t);
      await wait(
        t,
        () => find.text('Could not convert to PDF').evaluate().isNotEmpty,
      );
      expect(publisher.names, isEmpty);
      expect(bar(t).hasUnsavedChanges, isTrue);
      await t.runAsync(() async {
        expect(await source.readAsBytes(), original);
      });
      publisher.fail = false;
      await t.tap(find.text('Try again'));
      await t.pump();
      await wait(t, () => find.text('PDF RESULT').evaluate().isNotEmpty);
      expect(pdf.snapshots, hasLength(2));
      expect(publisher.names, hasLength(1));
    },
  );

  for (final entry in [('vi', Brightness.light), ('en', Brightness.dark)]) {
    testWidgets('real editor progress preview ${entry.$1} ${entry.$2}', (
      t,
    ) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.runAsync(() async {
        await (FontLoader('SF Pro Text')
              ..addFont(
                rootBundle.load('assets/fonts/sf_pro/SF-Pro-Text-Regular.otf'),
              )
              ..addFont(
                rootBundle.load('assets/fonts/sf_pro/SF-Pro-Text-Semibold.otf'),
              ))
            .load();
        await (FontLoader('NotoSans')
              ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf')))
            .load();
        await (FontLoader(
          'MaterialIcons',
        )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      });
      await open(t, locale: Locale(entry.$1), brightness: entry.$2);
      pdf.gate = Completer<void>();
      publisher.gate = Completer<void>();
      await convert(t, previewName: 'check-${entry.$1}-${entry.$2.name}');
      await wait(t, () => pdf.report != null);
      pdf.report!(
        const WordPdfProgress(
          WordPdfStage.rendering,
          completedPages: 8,
          totalPages: 12,
        ),
      );
      await t.pump();
      expect(find.byType(Dialog), findsNothing);
      expect(
        t
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator).last,
            )
            .value,
        8 / 12,
      );
      expect(find.byType(WordPdfConversionPage<Object>), findsOneWidget);
      await capture(t, 'editor-${entry.$1}-${entry.$2.name}');
      pdf.report!(const WordPdfProgress(WordPdfStage.validating));
      await t.pump();
      expect(find.text('67%'), findsNothing);
      expect(
        t
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator).last,
            )
            .value,
        isNull,
      );
      pdf.gate!.complete();
      await wait(
        t,
        () =>
            t
                .widget<WordPdfConversionPage<Object>>(
                  find.byType(WordPdfConversionPage<Object>),
                )
                .task
                .value
                .stage ==
            WordPdfStage.saving,
      );
      expect(find.text('PDF RESULT'), findsNothing);
      publisher.gate!.complete();
      await wait(t, () => find.text('PDF RESULT').evaluate().isNotEmpty);
      expect(publisher.names, hasLength(1));
      pdf.report!(
        const WordPdfProgress(
          WordPdfStage.rendering,
          completedPages: 9,
          totalPages: 12,
        ),
      );
      await t.pump();
      expect(t.takeException(), isNull);
    });
  }
}

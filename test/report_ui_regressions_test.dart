import 'dart:convert';
import 'dart:typed_data';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/screens/document_editor_page.dart';
import 'package:document_app/src/screens/tool_output_preview_page.dart';
import 'package:document_app/src/services/tool_output_store.dart';
import 'package:document_app/src/widgets/document_color_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as syncfusion;

Widget app(GoRouter router) => MaterialApp.router(
  routerConfig: router,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
);

Future<Uint8List> _pdfWithText(String value) async {
  final document = syncfusion.PdfDocument();
  document.pages.add().graphics.drawString(
    value,
    syncfusion.PdfStandardFont(syncfusion.PdfFontFamily.helvetica, 18),
    bounds: const Rect.fromLTWH(30, 30, 400, 40),
  );
  final bytes = Uint8List.fromList(await document.save());
  document.dispose();
  return bytes;
}

void main() {
  testWidgets(
    'editor opened as root returns home without popping an empty stack',
    (tester) async {
      final item = FileItem(
        id: 'missing',
        name: 'blank.xlsx',
        type: DocumentFileType.xlsx,
        location: const MissingLocation('test'),
        sizeBytes: 0,
        modifiedAt: DateTime(2026),
      );
      final router = GoRouter(
        initialLocation: '/editor',
        routes: [
          GoRoute(
            path: '/editor',
            builder: (_, _) => DocumentEditorPage(item: item),
          ),
          GoRoute(
            path: '/home',
            builder: (_, _) => const Scaffold(body: Text('Returned home')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(app(router));
      await tester.pumpAndSettle();
      expect(router.canPop(), isFalse);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Returned home'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('output selector shows each result, saves all and returns home', (
    tester,
  ) async {
    final repository = _MemoryRepository();
    final files = _MemoryFiles();
    ToolOutputPart part(String name, String content) => ToolOutputPart(
      name: name,
      type: DocumentFileType.unknown,
      bytes: Uint8List.fromList(utf8.encode(content)),
    );
    final draft = ToolOutputDraft(
      primary: part('first.txt', 'First output'),
      more: [part('second.txt', 'Second output')],
    );
    final router = GoRouter(
      initialLocation: '/preview',
      routes: [
        GoRoute(
          path: '/preview',
          builder: (_, _) => ToolOutputPreviewPage(
            draft: draft,
            outputStore: LocalToolOutputStore(
              fileService: files,
              repository: repository,
              persistMetadata: () async {},
            ),
          ),
        ),
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: Text('Returned home')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(app(router));
    await tester.pumpAndSettle();
    final resultsList = find.byType(ListView).first;
    await tester.drag(resultsList, const Offset(0, -1000));
    await tester.pumpAndSettle();
    expect(find.text('First output'), findsOneWidget);
    await tester.drag(resultsList, const Offset(0, 1000));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('second.txt').last);
    await tester.pumpAndSettle();
    await tester.drag(resultsList, const Offset(0, -1000));
    await tester.pumpAndSettle();
    expect(find.text('Second output'), findsOneWidget);
    await tester.drag(resultsList, const Offset(0, 1000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await repository.list(), hasLength(2));
    expect(files.content.keys, containsAll(['first.txt', 'second.txt']));
    expect(find.text('Home'), findsOneWidget);
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.text('Returned home'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'saved tool output print and share resolve edited bytes after editor returns',
    (tester) async {
      final repository = _MemoryRepository();
      final files = _MemoryFiles();
      final original = await _pdfWithText('Original output');
      final edited = await _pdfWithText('Edited output');
      Uint8List? printed;
      Uint8List? shared;
      String? printedName;
      String? sharedName;
      final draft = ToolOutputDraft(
        primary: ToolOutputPart(
          name: 'result.pdf',
          type: DocumentFileType.pdf,
          bytes: original,
        ),
      );
      final router = GoRouter(
        initialLocation: '/preview',
        routes: [
          GoRoute(
            path: '/preview',
            builder: (_, _) => ToolOutputPreviewPage(
              draft: draft,
              outputStore: LocalToolOutputStore(
                fileService: files,
                repository: repository,
                persistMetadata: () async {},
                changes: repository,
              ),
              printOutput: (bytes, name) async {
                printed = bytes;
                printedName = name;
              },
              shareOutput: (bytes, name) async {
                shared = bytes;
                sharedName = name;
              },
            ),
          ),
          GoRoute(
            path: '/editor',
            builder: (context, state) {
              final item = state.extra! as FileItem;
              return Scaffold(
                body: TextButton(
                  onPressed: () async {
                    await files.write(item, edited);
                    final renamed = item.copyWith(
                      name: 'renamed-result.pdf',
                      location: const SandboxLocation('renamed-result.pdf'),
                      sizeBytes: edited.length,
                      modifiedAt: DateTime(2026, 10, 27, 12),
                    );
                    files.content['renamed-result.pdf'] = files.content.remove(
                      item.name,
                    )!;
                    await repository.save(renamed);
                    if (context.mounted) context.pop();
                  },
                  child: const Text('Edit and return'),
                ),
              );
            },
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(app(router));
      await tester.pumpAndSettle();
      final resultList = find.byType(ListView).first;
      await tester.drag(resultList, const Offset(0, -1200));
      await tester.pumpAndSettle();
      final initialPreviewRef =
          tester.widget<PdfViewer>(find.byType(PdfViewer).first).documentRef
              as PdfDocumentRefData;
      final initialPreviewDocument = syncfusion.PdfDocument(
        inputBytes: initialPreviewRef.data,
      );
      try {
        expect(
          syncfusion.PdfTextExtractor(initialPreviewDocument).extractText(),
          contains('Original output'),
        );
      } finally {
        initialPreviewDocument.dispose();
      }
      await tester.drag(resultList, const Offset(0, 1200));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(await repository.list(), hasLength(1));

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Edit and return'), findsOneWidget);
      await tester.tap(find.text('Edit and return'));
      await tester.pumpAndSettle();

      await tester.drag(resultList, const Offset(0, -1200));
      await tester.pumpAndSettle();
      final refreshedPreviewRef =
          tester.widget<PdfViewer>(find.byType(PdfViewer).first).documentRef
              as PdfDocumentRefData;
      final refreshedPreviewDocument = syncfusion.PdfDocument(
        inputBytes: refreshedPreviewRef.data,
      );
      try {
        final previewText = syncfusion.PdfTextExtractor(
          refreshedPreviewDocument,
        ).extractText();
        expect(previewText, contains('Edited output'));
        expect(previewText, isNot(contains('Original output')));
      } finally {
        refreshedPreviewDocument.dispose();
      }
      await tester.drag(resultList, const Offset(0, 1200));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Print'));
      await tester.tap(find.text('Print'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Share'));
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();

      expect(printed, isNotNull);
      expect(shared, isNotNull);
      expect(printedName, 'renamed-result.pdf');
      expect(sharedName, 'renamed-result.pdf');
      final printedDocument = syncfusion.PdfDocument(inputBytes: printed!);
      final sharedDocument = syncfusion.PdfDocument(inputBytes: shared!);
      try {
        expect(
          syncfusion.PdfTextExtractor(printedDocument).extractText(),
          contains('Edited output'),
        );
        expect(
          syncfusion.PdfTextExtractor(sharedDocument).extractText(),
          contains('Edited output'),
        );
        expect(
          syncfusion.PdfTextExtractor(printedDocument).extractText(),
          isNot(contains('Original output')),
        );
      } finally {
        printedDocument.dispose();
        sharedDocument.dispose();
      }
      printed = null;
      await repository.delete('result.pdf');
      await tester.pumpAndSettle();
      final lookupsBeforePrint = repository.findByIdCalls;
      await tester.drag(find.byType(ListView).first, const Offset(0, 280));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Print'));
      await tester.pumpAndSettle();
      expect(repository.findByIdCalls, greaterThan(lookupsBeforePrint));
      expect(
        printed,
        isNull,
        reason: 'A deleted saved output must not fall back to draft bytes.',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('color control offers swatches and validated custom hex input', (
    tester,
  ) async {
    Color? selected;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  selected = await showDocumentColorPicker(context),
              child: const Text('Choose color'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Choose color'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('#F20D17'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.colorize_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), '#12AB34');
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(selected, const Color(0xff12ab34));
  });
}

class _MemoryFiles implements FileService {
  final content = <String, List<int>>{};
  @override
  Future<FileItem> importBytes({
    required List<int> bytes,
    required String name,
    FileBytesValidator? validate,
  }) async {
    await validate?.call(bytes);
    content[name] = bytes;
    return FileItem(
      id: name,
      name: name,
      type: DocumentFileType.fromFileName(name),
      location: SandboxLocation(name),
      sizeBytes: bytes.length,
      modifiedAt: DateTime(2026),
    );
  }

  @override
  Future<List<int>> read(FileItem item) async => content[item.name]!;
  @override
  Future<void> write(FileItem item, List<int> bytes) async {
    content[item.name] = bytes;
  }

  @override
  Future<void> delete(FileItem item) async {
    content.remove(item.name);
  }
}

class _MemoryRepository extends ChangeNotifier implements FileRepository {
  final items = <String, FileItem>{};
  int findByIdCalls = 0;
  @override
  Future<List<FileItem>> list({
    String? query,
    DocumentFileType? type,
    String? folderId,
    bool favoritesOnly = false,
  }) async => items.values.toList();
  @override
  Future<FileItem?> findById(String id) async {
    findByIdCalls++;
    return items[id];
  }

  @override
  Future<void> delete(String id) async {
    items.remove(id);
    notifyListeners();
  }

  @override
  Future<void> save(FileItem item) async {
    items[item.id] = item;
    notifyListeners();
  }
}

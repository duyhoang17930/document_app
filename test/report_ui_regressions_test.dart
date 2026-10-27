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

Widget app(GoRouter router) => MaterialApp.router(
  routerConfig: router,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
);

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

class _MemoryRepository implements FileRepository {
  final items = <String, FileItem>{};
  @override
  Future<List<FileItem>> list({
    String? query,
    DocumentFileType? type,
    String? folderId,
    bool favoritesOnly = false,
  }) async => items.values.toList();
  @override
  Future<FileItem?> findById(String id) async => items[id];
  @override
  Future<void> save(FileItem item) async {
    items[item.id] = item;
  }

  @override
  Future<void> delete(String id) async {
    items.remove(id);
  }
}

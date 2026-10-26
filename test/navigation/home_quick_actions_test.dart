import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/navigation/app_shell.dart';
import 'package:document_app/src/screens/app_pages.dart';
import 'package:document_app/src/screens/tool_input_args.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/word_test_helpers.dart';

void main() {
  configureWordTestStorage();

  testWidgets('Home creates named Word, Excel and PowerPoint files directly', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final created = <FileItem>[];
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, _) =>
              const AppShell(location: '/home', child: SizedBox()),
        ),
        GoRoute(
          path: '/editor',
          builder: (_, state) {
            created.add(state.extra as FileItem);
            return const Scaffold(body: Text('Editor route'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    final l = AppLocalizations.of(tester.element(find.byType(AppShell)));

    Future<void> create(
      String label,
      String name,
      DocumentFileType type,
    ) async {
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
      final field = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextField),
      );
      expect(field, findsOneWidget);
      await tester.enterText(field, name);
      await tester.tap(find.text(l.create).last);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final deadline = DateTime.now().add(const Duration(seconds: 10));
        while (DateTime.now().isBefore(deadline)) {
          await tester.pump();
          if (find.text('Editor route').evaluate().isNotEmpty) return;
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await tester.pumpAndSettle();
      expect(find.text('Editor route'), findsOneWidget);
      expect(created.last.type, type);
      expect(created.last.name, '$name.${type.extension}');
      router.pop();
      await tester.pump(const Duration(milliseconds: 250));
    }

    await create(l.newDocument, 'Home Word', DocumentFileType.docx);
    await create(l.newSpreadsheet, 'Home Sheet', DocumentFileType.xlsx);
    await create(l.newPresentation, 'Home Slides', DocumentFileType.pptx);
    await tester.runAsync(() async {
      for (final item in created) {
        expect(
          await LocalDocumentLibrary.instance.repository.findById(item.id),
          isNotNull,
        );
        expect(
          (await LocalDocumentLibrary.instance.fileService!.read(
            item,
          )).isNotEmpty,
          isTrue,
        );
      }
    });
  });

  testWidgets('Home PDF actions open their tool input directly', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? action;
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, _) =>
              const AppShell(location: '/home', child: SizedBox()),
        ),
        GoRoute(
          path: '/tool-input',
          builder: (_, state) {
            action = (state.extra as ToolInputArgs).action;
            return Scaffold(body: Text(action!));
          },
        ),
        GoRoute(
          path: '/tools',
          builder: (_, _) => const Scaffold(body: Text('Tools tab')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    final l = AppLocalizations.of(tester.element(find.byType(AppShell)));

    Future<void> open(String label, String expected) async {
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
      expect(action, expected);
      router.pop();
      await tester.pump(const Duration(milliseconds: 250));
    }

    await open(l.imageToPdf, 'imageToPdf');
    await open(l.wordToPdf, 'wordToPdf');
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.allTools).last);
    await tester.pumpAndSettle();
    expect(find.text('Tools tab'), findsOneWidget);
    expect(router.routeInformationProvider.value.uri.path, '/tools');
  });
}

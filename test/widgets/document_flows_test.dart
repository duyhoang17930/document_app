import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/screens/app_pages.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pdf/widgets.dart' as pw;
import '../support/word_test_helpers.dart';
import '../word_pdf/word_pdf_ui_test.dart' show wait;

void main() {
  configureWordTestStorage();
  testWidgets('filtering retains selected tool input and opens that document', (
    t,
  ) async {
    final library = LocalDocumentLibrary.instance;
    late FileItem source;
    await t.runAsync(() async {
      final pdf = pw.Document()
        ..addPage(pw.Page(build: (_) => pw.Text('Synthetic')));
      source = await library.fileService!.importBytes(
        bytes: await pdf.save(),
        name: 'selected.pdf',
      );
      await library.repository.save(source);
    });
    FileItem? received;
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => ToolInputPage(
            args: ToolInputArgs(
              action: 'annotate',
              label: 'Annotate',
              initialFile: source,
            ),
          ),
        ),
        GoRoute(
          path: '/editor',
          builder: (_, state) {
            received = state.extra as FileItem;
            return const Scaffold(body: Text('Opened'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await t.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    );
    await wait(t, () => find.text(source.name).evaluate().isNotEmpty);
    await t.enterText(find.byType(TextField), 'no-matching-file');
    await wait(t, () => find.text(source.name).evaluate().isEmpty);
    expect(find.text('1 files selected'), findsOneWidget);
    await t.ensureVisible(find.text('Continue'));
    await t.tap(find.text('Continue'));
    await wait(t, () => received != null);
    expect(received!.id, source.id);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets(
    'blank template asks for name; cancel creates no output; named file opens',
    (t) async {
      final library = LocalDocumentLibrary.instance;
      var before = 0;
      await t.runAsync(() async {
        before = (await library.repository.list()).length;
      });
      FileItem? received;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) =>
                const Scaffold(body: TemplatesPage(kind: 'xlsx')),
          ),
          GoRoute(
            path: '/editor',
            builder: (_, state) {
              received = state.extra as FileItem;
              return const Scaffold(body: Text('Opened'));
            },
          ),
        ],
      );
      addTearDown(router.dispose);
      await t.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      );
      await t.pumpAndSettle();
      final l = AppLocalizations.of(t.element(find.byType(TemplatesPage)));
      await t.tap(find.text(l.blankDocument));
      await t.pumpAndSettle();
      await t.tap(find.text(l.cancel));
      await t.pumpAndSettle();
      await t.runAsync(() async {
        expect((await library.repository.list()).length, before);
      });
      await t.tap(find.text(l.blankDocument));
      await t.pumpAndSettle();
      final field = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await t.enterText(field, '');
      await t.tap(find.text(l.create));
      await t.pump();
      expect(find.text(l.uiNameRequired), findsOneWidget);
      await t.enterText(field, 'Named workbook');
      await t.tap(find.text(l.create));
      await wait(t, () => received != null);
      expect(received!.name, 'Named workbook.xlsx');
      await t.runAsync(() async {
        expect(await library.repository.findById(received!.id), isNotNull);
        expect((await library.fileService!.read(received!)).isNotEmpty, isTrue);
      });
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );
}

import 'dart:async';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/screens/app_pages.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../support/word_test_helpers.dart';
import 'word_pdf_storage_test.dart' show testPdf;
import 'word_pdf_ui_test.dart' show wait;

class _Renderer extends WordPdfService {
  final gate = Completer<void>();
  late Uint8List output;
  WordPdfProgressCallback? report;
  Uint8List? snapshot;
  @override
  Future<Uint8List> convert(
    Uint8List source, {
    WordPdfCancellation? cancellation,
    WordPdfMetrics? onMetrics,
    WordPdfCorrelationCallback? onCorrelationId,
    WordPdfProgressCallback? onProgress,
  }) async {
    snapshot = source;
    report = onProgress;
    await Future.any([gate.future, cancellation!.whenCancelled]);
    cancellation.check();
    return output;
  }
}

void main() {
  configureWordTestStorage();
  for (final cancel in [false, true]) {
    testWidgets(
      'file-list DOCX check and conversion publish only its current result; cancel=$cancel',
      (t) async {
        final library = LocalDocumentLibrary.instance;
        final renderer = _Renderer();
        late FileItem source;
        final original = LocalDocumentFactory.docx(text: 'Synthetic file list');
        await t.runAsync(() async {
          renderer.output = await testPdf('Current PDF output');
          source = await library.fileService!.importBytes(
            bytes: original,
            name: 'progress-$cancel.docx',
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
                  action: 'wordToPdf',
                  label: 'Word to PDF',
                  initialFile: source,
                ),
                wordPdf: renderer,
              ),
            ),
            GoRoute(
              path: '/result',
              builder: (_, state) {
                received = state.extra! as FileItem;
                return Scaffold(body: Text('RESULT ${received!.name}'));
              },
            ),
          ],
        );
        addTearDown(router.dispose);
        await t.pumpWidget(
          ProviderScope(
            child: MaterialApp.router(
              routerConfig: router,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
            ),
          ),
        );
        await wait(t, () => find.text(source.name).evaluate().isNotEmpty);
        await t.ensureVisible(find.text(source.name));
        await t.tap(find.text(source.name));
        await t.pump();
        await t.pump(const Duration(milliseconds: 300));
        await wait(t, () {
          final button = find.byKey(const ValueKey('word-pdf-confirm-convert'));
          return button.evaluate().isNotEmpty &&
              t.widget<FilledButton>(button).onPressed != null;
        });
        expect(renderer.snapshot, isNull);
        await t.tap(find.byKey(const ValueKey('word-pdf-confirm-convert')));
        await t.pump();
        await wait(t, () => renderer.report != null);
        expect(find.byType(Dialog), findsNothing);
        expect(renderer.snapshot, original);
        renderer.report!(
          const WordPdfProgress(
            WordPdfStage.rendering,
            completedPages: 8,
            totalPages: 12,
          ),
        );
        await t.pump();
        expect(
          t
              .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator),
              )
              .value,
          8 / 12,
        );
        if (cancel) {
          await t.tap(find.text('Cancel conversion'));
          await wait(
            t,
            () => find
                .byKey(const ValueKey('word-pdf-converting'))
                .evaluate()
                .isEmpty,
          );
          expect(received, isNull);
        } else {
          renderer.gate.complete();
          await wait(t, () => received != null);
          expect(received!.name, 'progress-false.pdf');
          await t.runAsync(() async {
            expect(await library.fileService!.read(received!), renderer.output);
            expect(await library.repository.findById(received!.id), isNotNull);
          });
        }
        await t.runAsync(() async {
          expect(await library.fileService!.read(source), original);
          final outputs = (await library.repository.list()).where(
            (f) => f.name == 'progress-$cancel.pdf',
          );
          expect(outputs, hasLength(cancel ? 0 : 1));
        });
      },
    );
  }
}

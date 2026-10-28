import 'dart:async';
import 'dart:io';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';
import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:document_app/engines/docx/src/web/offline_word_server.dart';
import 'package:document_app/engines/docx/src/web/offline_word_surface.dart';
import 'package:document_app/engines/docx/src/web/offline_word_webview_pool.dart';
import 'package:document_app/src/screens/document_editor_page.dart';
import 'package:document_app/src/screens/word_print_sheet.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_service.dart';
import 'package:document_app/src/services/word_print_service.dart';
import 'package:document_app/src/services/word_review_identity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/word_pdf_fixture.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'profile DOCX editor to Android system print preview with a cold PDF cache miss',
    (tester) async {
      final root = await Directory.systemTemp.createTemp('word-print-e2e-');
      GoRouter? router;
      await OfflineWordServer.retainForApp();
      addTearDown(() async {
        router?.dispose();
        await OfflineWordWebViewPool.release();
        await OfflineWordServer.releaseForApp();
        await root.delete(recursive: true);
      });

      const pdfService = WordPdfService();
      const printService = WordPrintService();
      final source = await wordPdfFixture(
        breakOnlyInk: true,
        marker: 'E2E-PRINT-EDITOR-COLD-MISS',
      );
      final sourceFile = File('${root.path}/e2e-print.docx');
      await sourceFile.writeAsBytes(source, flush: true);
      final item = FileItem(
        id: 'e2e-print',
        name: 'e2e-print.docx',
        type: DocumentFileType.docx,
        location: SandboxLocation(sourceFile.path),
        sizeBytes: source.length,
        modifiedAt: DateTime.now(),
      );
      final correlationId =
          'print-e2e-${DateTime.now().microsecondsSinceEpoch}';
      var isRepeatConversion = false;
      final metrics = <String, Object?>{
        'correlationId': correlationId,
        'pdfConversion': <String, num>{},
        'repeatPdfConversion': <String, num>{},
      };
      final tapWatch = Stopwatch();
      final printUiWatch = Stopwatch();

      final warmupWatch = Stopwatch()..start();
      await OfflineWordWebViewPool.prewarm();
      metrics['appWebViewWarmupMs'] = warmupWatch.elapsedMilliseconds;

      router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Scaffold(
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      key: const ValueKey('e2e-open-docx'),
                      onPressed: () => context.push('/editor'),
                      child: const Text('Open DOCX'),
                    ),
                    TextButton(
                      key: const ValueKey('e2e-open-print'),
                      onPressed: () async {
                        tapWatch.start();
                        debugPrint(
                          '[WordPrintFlow] id=$correlationId phase=user_print_tap',
                        );
                        await WordPrintSheet.show(
                          context,
                          correlationId: correlationId,
                          preparePdf: () async {
                            debugPrint(
                              '[WordPrintFlow] id=$correlationId phase=conversion_start',
                            );
                            return pdfService.convert(
                              source,
                              onCorrelationId: (id) => debugPrint(
                                '[WordPrintFlow] id=$correlationId phase=conversion_id conversionId=$id',
                              ),
                              onMetrics: (value) {
                                final key = isRepeatConversion
                                    ? 'repeatPdfConversion'
                                    : 'pdfConversion';
                                (metrics[key]! as Map<String, num>).addAll(
                                  value,
                                );
                              },
                            );
                          },
                          name: item.name,
                          service: printService,
                          discoverPrinters: () async => const WordPrinterList(
                            printers: [],
                            nativePicker: false,
                          ),
                        );
                      },
                      child: const Text('Print DOCX'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/editor',
            builder: (_, _) => DocumentEditorPage(
              item: item,
              fileService: SandboxFileService(root: root),
              wordDraftStore: WordDraftStore(
                root: Directory('${root.path}/drafts'),
              ),
              reviewIdentity: WordReviewIdentity(
                root: Directory('${root.path}/settings'),
              ),
            ),
          ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp.router(routerConfig: router, theme: AppTheme.light()),
      );

      final editorWatch = Stopwatch()..start();
      await tester.tap(find.byKey(const ValueKey('e2e-open-docx')));
      await tester.pump();
      OfflineWordController? controller;
      await tester.runAsync(() async {
        final deadline = DateTime.now().add(const Duration(minutes: 2));
        while (DateTime.now().isBefore(deadline)) {
          final surface = find.byType(OfflineWordSurface);
          if (surface.evaluate().isNotEmpty) {
            controller = tester.widget<OfflineWordSurface>(surface).controller;
            if (controller!.ready || controller!.error != null) break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 40));
          await tester.pump(const Duration(milliseconds: 20));
        }
      });
      expect(controller, isNotNull);
      expect(controller!.error, isNull);
      expect(controller!.ready, isTrue);
      metrics['editorInteractiveMs'] = editorWatch.elapsedMilliseconds;

      // Keep the editor's static WebView resources warm, then time a genuinely
      // new PDF snapshot in the same app process and loopback origin.
      router.go('/');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('e2e-open-print')));
      await tester.pump();
      await tester.runAsync(() async {
        final deadline = DateTime.now().add(const Duration(minutes: 2));
        while (find
                .byKey(const ValueKey('word-print-preview'))
                .evaluate()
                .isEmpty &&
            DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 40));
          await tester.pump(const Duration(milliseconds: 20));
        }
      });
      expect(find.byKey(const ValueKey('word-print-preview')), findsOneWidget);
      expect((metrics['pdfConversion']! as Map<String, num>)['cacheHit'], 0);
      metrics['tapToAppPreviewReadyMs'] = tapWatch.elapsedMilliseconds;
      debugPrint(
        '[WordPrintFlow] id=$correlationId phase=app_preview_ready ms=${tapWatch.elapsedMilliseconds}',
      );

      await tester.tap(find.byKey(const ValueKey('word-print-printer')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('word-print-system-printer')));
      await tester.pumpAndSettle();
      final submit = tester.widget<IconButton>(
        find.byKey(const ValueKey('word-print-submit')),
      );
      expect(submit.onPressed, isNotNull);
      binding.reportData = {'e2ePrintMetrics': metrics};

      debugPrint(
        '[WordPrintFlow] id=$correlationId phase=system_print_button_tap',
      );
      printUiWatch.start();
      await tester.tap(find.byKey(const ValueKey('word-print-submit')));
      await tester.pump();

      await tester.runAsync(() async {
        final deadline = DateTime.now().add(const Duration(minutes: 2));
        var leftFlutterActivity = false;
        while (DateTime.now().isBefore(deadline)) {
          final state = WidgetsBinding.instance.lifecycleState;
          if (state == AppLifecycleState.inactive ||
              state == AppLifecycleState.paused) {
            leftFlutterActivity = true;
            metrics.putIfAbsent(
              'printTapToAndroidActivityMs',
              () => printUiWatch.elapsedMilliseconds,
            );
          }
          if (leftFlutterActivity && state == AppLifecycleState.resumed) return;
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        throw TimeoutException('Android Print UI was not dismissed in time.');
      });

      metrics['androidPrintUiDismissed'] = true;

      // Reopen the same print flow to distinguish the Android UI latency from
      // first-time PDF rendering. This must be a cache hit for the same exact
      // DOCX snapshot; the system print activity is dismissed between runs.
      await tester.pumpAndSettle();
      router.go('/');
      await tester.pumpAndSettle();
      isRepeatConversion = true;
      final repeatTapWatch = Stopwatch()..start();
      await tester.tap(find.byKey(const ValueKey('e2e-open-print')));
      await tester.pump();
      await tester.runAsync(() async {
        final deadline = DateTime.now().add(const Duration(minutes: 2));
        while (find
                .byKey(const ValueKey('word-print-preview'))
                .evaluate()
                .isEmpty &&
            DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 40));
          await tester.pump(const Duration(milliseconds: 20));
        }
      });
      expect(find.byKey(const ValueKey('word-print-preview')), findsOneWidget);
      expect(
        (metrics['repeatPdfConversion']! as Map<String, num>)['cacheHit'],
        1,
      );
      metrics['repeatTapToAppPreviewReadyMs'] =
          repeatTapWatch.elapsedMilliseconds;

      await tester.tap(find.byKey(const ValueKey('word-print-printer')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('word-print-system-printer')));
      await tester.pumpAndSettle();
      final repeatSubmit = tester.widget<IconButton>(
        find.byKey(const ValueKey('word-print-submit')),
      );
      expect(repeatSubmit.onPressed, isNotNull);
      final repeatPrintUiWatch = Stopwatch()..start();
      debugPrint(
        '[WordPrintFlow] id=$correlationId phase=repeat_system_print_button_tap',
      );
      await tester.tap(find.byKey(const ValueKey('word-print-submit')));
      await tester.pump();
      await tester.runAsync(() async {
        final deadline = DateTime.now().add(const Duration(minutes: 2));
        var leftFlutterActivity = false;
        while (DateTime.now().isBefore(deadline)) {
          final state = WidgetsBinding.instance.lifecycleState;
          if (state == AppLifecycleState.inactive ||
              state == AppLifecycleState.paused) {
            leftFlutterActivity = true;
            metrics.putIfAbsent(
              'repeatPrintTapToAndroidActivityMs',
              () => repeatPrintUiWatch.elapsedMilliseconds,
            );
          }
          if (leftFlutterActivity && state == AppLifecycleState.resumed) return;
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        throw TimeoutException('Repeated Android Print UI was not dismissed.');
      });
      metrics['repeatAndroidPrintUiDismissed'] = true;
      binding.reportData = {'e2ePrintMetrics': metrics};
    },
    timeout: const Timeout(Duration(minutes: 8)),
  );
}

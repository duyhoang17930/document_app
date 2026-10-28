import 'dart:io';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';
import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:document_app/engines/docx/src/web/offline_word_surface.dart';
import 'package:document_app/engines/docx/src/web/offline_word_webview_pool.dart';
import 'package:document_app/src/screens/document_editor_page.dart';
import 'package:document_app/src/services/word_review_identity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/word_pdf_fixture.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'profile DOCX open reaches interactive editor for five consecutive opens',
    (tester) async {
      final root = await Directory.systemTemp.createTemp('docx-open-profile-');
      GoRouter? router;
      try {
        final source = await wordPdfFixture(breakOnlyInk: true);
        final sourceFile = File('${root.path}/profile.docx');
        await sourceFile.writeAsBytes(source, flush: true);
        final item = FileItem(
          id: 'docx-open-profile',
          name: 'profile.docx',
          type: DocumentFileType.docx,
          location: SandboxLocation(sourceFile.path),
          sizeBytes: source.length,
          modifiedAt: DateTime.now(),
        );

        final warmupWatch = Stopwatch()..start();
        await OfflineWordWebViewPool.prewarm();
        final warmupMs = warmupWatch.elapsedMilliseconds;
        final metrics = <Map<String, num>>[];
        binding.reportData = {'warmupMs': warmupMs, 'openMetrics': metrics};

        router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (context, _) => Scaffold(
                body: Center(
                  child: TextButton(
                    key: const ValueKey('profile-open-docx'),
                    onPressed: () => context.push('/editor'),
                    child: const Text('Open DOCX'),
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

        for (var sample = 1; sample <= 5; sample++) {
          final watch = Stopwatch()..start();
          await tester.tap(find.byKey(const ValueKey('profile-open-docx')));
          await tester.pump();

          OfflineWordController? controller;
          final deadline = DateTime.now().add(const Duration(seconds: 90));
          while (DateTime.now().isBefore(deadline)) {
            await tester.pump(const Duration(milliseconds: 50));
            final surfaceFinder = find.byType(OfflineWordSurface);
            if (surfaceFinder.evaluate().isEmpty) continue;
            controller = tester
                .widget<OfflineWordSurface>(surfaceFinder)
                .controller;
            if (controller.ready || controller.error != null) break;
          }

          expect(controller, isNotNull, reason: 'DOCX viewer was not attached');
          expect(controller!.error, isNull);
          expect(
            controller.ready,
            isTrue,
            reason: 'DOCX editor did not become interactive',
          );
          await tester.pump();
          metrics.add({
            'sample': sample,
            'interactiveMs': watch.elapsedMilliseconds,
          });

          router.go('/');
          await tester.pumpAndSettle();
          await Future<void>.delayed(const Duration(milliseconds: 30));
        }
      } finally {
        router?.dispose();
        await root.delete(recursive: true);
      }
    },
    timeout: const Timeout(Duration(minutes: 8)),
  );
}

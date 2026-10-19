import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:document_app/engines/docx/src/docx_file_store.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/engines/docx/src/drawing/docx_drawing_codec.dart';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';
import 'package:document_app/engines/docx/src/persistence/word_snapshot_builder.dart';
import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:document_app/engines/docx/src/web/offline_word_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:xml/xml.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'profile WebView preservation: edited save twice, reopen, draft and copy',
    (tester) async {
      const fixtures = {
        49: String.fromEnvironment('PRESERVATION_49'),
        50: String.fromEnvironment('PRESERVATION_50'),
        70: String.fromEnvironment('PRESERVATION_70'),
        100: String.fromEnvironment('PRESERVATION_100'),
      };
      final root = await getApplicationDocumentsDirectory();
      const store = DocxFileStore();
      final metrics = <Map<String, Object?>>[];
      binding.reportData = {'metrics': metrics};
      for (final entry in fixtures.entries) {
        expect(
          entry.value.isNotEmpty,
          isTrue,
          reason: 'Supply public fixture defines',
        );
        final pages = entry.key;
        var opening = prepareDrawingDocument(base64Decode(entry.value)).bytes;
        final target = File('${root.path}/preservation-$pages.docx');
        await store.write(target.uri, opening);
        for (final pass in [1, 2]) {
          final controller = OfflineWordController(sourceBytes: opening);
          try {
            await tester.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: OfflineWordSurface(
                    key: UniqueKey(),
                    bytes: opening,
                    controller: controller,
                  ),
                ),
              ),
            );
            final deadline = DateTime.now().add(const Duration(seconds: 100));
            while (!controller.ready &&
                controller.error == null &&
                DateTime.now().isBefore(deadline)) {
              await tester.pump(const Duration(milliseconds: 100));
            }
            expect(controller.error, isNull);
            expect(controller.ready, isTrue);
            final web = tester
                .widget<WebViewWidget>(find.byType(WebViewWidget))
                .platform
                .params
                .controller;
            await web.runJavaScript(
              'document.fonts.ready.then(() => window.__acceptanceFontsReady = true)',
            );
            while (await web.runJavaScriptReturningResult(
                      'window.__acceptanceFontsReady === true',
                    ) !=
                    true &&
                DateTime.now().isBefore(deadline)) {
              await tester.pump(const Duration(milliseconds: 100));
            }
            final actualPages = await web.runJavaScriptReturningResult(
              'window.wordEditor.editor.activeEditor.presentationEditor.getLayoutSnapshot().layout.pages.length',
            );
            expect(actualPages, pages);
            final changes = await web.runJavaScriptReturningResult('''(() => {
            const main = window.wordEditor.editor.activeEditor;
            const active = main.presentationEditor?.getActiveEditor?.() ?? main;
            const targets = [...new Set([1, Math.ceil($pages/2), $pages])];
            const positions = [];
            active.state.doc.descendants((node,pos) => {
              if(node.isText && targets.some(n => node.text.includes('PAGE-'+String(n).padStart(3,'0')))) positions.push(pos);
            });
            if(positions.length !== targets.length) throw new Error('Missing markers');
            for(const pos of positions.reverse()) {
              if(!active.commands.setTextSelection({from:pos,to:pos})) throw new Error('Selection rejected');
              window.wordEditor.insertText('ANDROID-$pass tiếng Việt ');
            }
            return positions.length;
          })()''');
            expect(changes, 3);
            await tester.pump(const Duration(milliseconds: 100));
            final before = wordSourceHash(await store.read(target.uri));
            final samples = <String, int>{};
            final watch = Stopwatch()..start();
            var lastTick = 0, maxTickGap = 0;
            final heartbeat = Timer.periodic(const Duration(milliseconds: 50), (
              _,
            ) {
              final now = watch.elapsedMilliseconds;
              if (now - lastTick > maxTickGap) maxTickGap = now - lastTick;
              lastTick = now;
            });
            late WordExport snapshot;
            try {
              snapshot = await controller.exportDocument(
                onPhase: (phase) => samples[phase] = watch.elapsedMilliseconds,
                edits: WordSnapshotEdits('{"version":1,"strokes":[]}', [], {}, {
                  'acceptance': pass,
                }),
              );
              final drafts = WordDraftStore(
                root: Directory('${root.path}/drafts-$pages'),
              );
              await drafts.write(
                documentId: 'fixture-$pages',
                sourceHash: before,
                session: 'android-acceptance',
                revision: pass,
                bytes: snapshot.bytes,
              );
              final recovered = await drafts.read(
                'fixture-$pages',
                before,
                sourceBytes: opening,
              );
              expect(recovered.kind, WordDraftKind.available);
              expect(
                validatedDocxPackage(
                  recovered.bytes!,
                ).readXml('word/document.xml').innerText,
                contains('ANDROID-$pass'),
              );
              expect(wordSourceHash(await store.read(target.uri)), before);
              await store.write(
                File('${root.path}/copy-$pages.docx').uri,
                snapshot.bytes,
              );
              expect(controller.isDirty, isTrue);
              await store.write(target.uri, snapshot.bytes);
              controller.markSaved(snapshot.revision);
            } finally {
              heartbeat.cancel();
            }
            final reopened = await store.read(target.uri);
            final package = validatedDocxPackage(reopened);
            final xml = package.readXml('word/document.xml');
            final sourcePackage = validatedDocxPackage(opening);
            Map<String, int> instructions(XmlDocument xml) {
              final counts = <String, int>{};
              for (final text in [
                ...xml.findAllElements('w:instrText').map((e) => e.innerText),
                ...xml
                    .findAllElements('w:fldSimple')
                    .map((e) => e.getAttribute('w:instr')!),
              ]) {
                counts.update(text, (n) => n + 1, ifAbsent: () => 1);
              }
              return counts;
            }

            for (final n in [1, (pages / 2).ceil(), pages]) {
              final p = xml
                  .findAllElements('w:p')
                  .where(
                    (p) => p.innerText.contains(
                      'PAGE-${n.toString().padLeft(3, '0')}',
                    ),
                  )
                  .single;
              for (var edit = 1; edit <= pass; edit++) {
                expect(p.innerText, contains('ANDROID-$edit tiếng Việt'));
              }
            }
            expect(xml.findAllElements('w:tbl'), hasLength(pages));
            expect(xml.findAllElements('w:sdt'), hasLength(1));
            expect(
              xml.findAllElements('w:alias').single.getAttribute('w:val'),
              'Fixture control',
            );
            expect(
              xml
                  .findAllElements('w:sdtPr')
                  .single
                  .findElements('w:id')
                  .single
                  .getAttribute('w:val'),
              '100001',
            );
            expect(xml.innerText, contains('Protected control content'));
            for (final name in sourcePackage.partNames.where(
              (n) =>
                  n.startsWith('word/media/') ||
                  n.startsWith('customXml/') ||
                  n.startsWith('word/embeddings/'),
            )) {
              expect(package.partBytes(name), sourcePackage.partBytes(name));
            }
            for (final name in [
              'word/document.xml',
              'word/header1.xml',
              'word/footer1.xml',
            ]) {
              expect(
                instructions(package.readXml(name)),
                instructions(sourcePackage.readXml(name)),
              );
            }
            metrics.add({
              'pages': pages,
              'actualPages': actualPages,
              'pass': pass,
              'sourceBytes': opening.length,
              'outputBytes': reopened.length,
              'sourceUncompressedBytes': sourcePackage.uncompressedBytes,
              'sourceParts': sourcePackage.partNames.length,
              'worker': controller.lastExportMetrics,
              'saveAndDraftAndCopyMs': watch.elapsedMilliseconds,
              'phaseBeginMs': samples,
              'maxDartHeartbeatGapMs': maxTickGap,
            });
            opening = prepareDrawingDocument(reopened).bytes;
          } finally {
            await tester.pumpWidget(const SizedBox());
            controller.dispose();
            await tester.pump(const Duration(milliseconds: 100));
          }
        }
      }
      await File(
        '${root.path}/preservation-metrics.json',
      ).writeAsString(jsonEncode(metrics));
    },
    timeout: const Timeout(Duration(minutes: 12)),
  );
}

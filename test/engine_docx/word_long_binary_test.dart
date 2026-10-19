import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/docx/src/docx_file_store.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/engines/docx/src/drawing/docx_drawing_codec.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_object.dart';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';
import 'package:document_app/engines/docx/src/persistence/word_snapshot_builder.dart';
import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:document_app/engines/docx/src/web/offline_word_server.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_preview.dart';
import 'package:xml/xml.dart';
import 'package:document_app/engines/docx/src/docx_document.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_service.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_codec.dart';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final spec in [
    (1, 'text'),
    (20, 'text'),
    (21, 'text'),
    (50, 'text'),
    (100, 'text'),
    (50, 'rich'),
    (100, 'rich'),
    (50, 'sections'),
    (100, 'review'),
    (100, 'media'),
    (49, 'semantics'),
    (50, 'semantics'),
    (70, 'semantics'),
    (100, 'semantics'),
    (49, 'toc'),
    (50, 'toc'),
    (70, 'toc'),
    (100, 'toc'),
  ]) {
    test(
      'real Dart server / Chromium ${spec.$1} pages ${spec.$2}',
      () async {
        final root = await Directory.systemTemp.createTemp('word-long-binary-');
        addTearDown(() => root.delete(recursive: true));
        final path = '${root.path}/source.docx';
        final created = await Process.run('python3', switch (spec.$2) {
          'toc' => [
            'tools/word_editor/tests/toc-preservation-fixture.py',
            path,
            '${spec.$1}',
          ],
          'semantics' => [
            'tools/word_editor/tests/preservation-fixture.py',
            '${spec.$1}',
            path,
          ],
          _ => [
            'tools/word_editor/tests/long-save-fixture.py',
            '${spec.$1}',
            spec.$2,
            path,
          ],
        });
        expect(created.exitCode, 0, reason: created.stderr.toString());
        final stats = jsonDecode(created.stdout.toString()) as Map;
        var source = prepareDrawingDocument(
          await File(path).readAsBytes(),
        ).bytes;
        const store = DocxFileStore();
        await store.write(Uri.file(path), source);
        final measurements = <Map<String, dynamic>>[];
        for (final pass in [1, 2]) {
          final controller = OfflineWordController(sourceBytes: source);
          final server = OfflineWordServer(
            source,
            exports: controller.exportInbox,
          );
          await server.start();
          controller.receive('{"type":"ready"}');
          controller.receive(
            jsonEncode({
              'type': 'reviewState',
              'state': {
                'tracking': DocxDocument(
                  validatedDocxPackage(source),
                ).trackChanges,
                'changes': [],
                'comments': [],
              },
            }),
          );
          Map<String, dynamic>? browser;
          controller.attach((script) async {
            final run = await Process.run('node', [
              'tools/word_editor/tests/binary-client.mjs',
              server.uri.toString(),
              script,
              '${spec.$1}',
              '$pass',
            ]);
            if (run.exitCode != 0) {
              throw StateError('binaryClient: ${run.stderr}');
            }
            browser = jsonDecode(run.stdout.toString()) as Map<String, dynamic>;
            for (final message in browser!['messages'] as List) {
              controller.receive(jsonEncode(message));
            }
          }, exportBase: server.uri);
          try {
            final watch = Stopwatch()..start();
            final ink =
                prepareDrawingDocument(source).ink ??
                '{"version":1,"strokes":[]}';
            final exported = await controller.exportDocument(
              captureEdits: (_) async => WordSnapshotEdits(
                ink,
                await renderDrawingPreviews(ink),
                readDrawingObjectSources(source),
                {'long-fixture': pass},
              ),
            );
            final hashBefore = sha256.convert(await store.read(Uri.file(path)));
            expect(hashBefore, sha256.convert(source));
            await store.write(Uri.file(path), exported.bytes);
            controller.markSaved(exported.revision);
            final reopened = await store.read(Uri.file(path));
            final package = validatedDocxPackage(reopened);
            final xml = package.readXml('word/document.xml');
            final text = xml.innerText;
            if (spec.$2 != 'text') {
              expect(
                xml.descendants
                    .whereType<XmlElement>()
                    .where((n) => n.name.local == 'tbl')
                    .length,
                spec.$1,
              );
              expect(
                package.partBytes('word/media/image1.png'),
                validatedDocxPackage(source).partBytes('word/media/image1.png'),
              );
            }
            final sourcePackage = validatedDocxPackage(source);
            if (spec.$2 == 'toc') {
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
              expect(
                xml
                    .findAllElements('w:fldChar')
                    .where((e) => e.getAttribute('w:fldCharType') == 'begin')
                    .length,
                sourcePackage
                        .readXml('word/document.xml')
                        .findAllElements('w:fldChar')
                        .where(
                          (e) => e.getAttribute('w:fldCharType') == 'begin',
                        )
                        .length +
                    sourcePackage
                        .readXml('word/document.xml')
                        .findAllElements('w:fldSimple')
                        .length,
              );
            }
            if (spec.$2 == 'semantics') {
              List<String> properties(XmlDocument xml) =>
                  xml
                      .findAllElements('w:sdtPr')
                      .single
                      .childElements
                      .map((e) => '${e.name.local}:${e.getAttribute('w:val')}')
                      .toList()
                    ..sort();
              expect(
                properties(xml),
                properties(sourcePackage.readXml('word/document.xml')),
              );
              expect(xml.findAllElements('w:sdt'), hasLength(1));
              expect(xml.innerText, contains('Protected control content'));
              expect(
                xml.findAllElements('w:sectPr').length,
                sourcePackage
                    .readXml('word/document.xml')
                    .findAllElements('w:sectPr')
                    .length,
              );
              for (final name in [
                'word/document.xml',
                'word/header1.xml',
                'word/footer1.xml',
              ]) {
                expect(
                  package
                      .readXml(name)
                      .findAllElements('w:instrText')
                      .map((e) => e.innerText),
                  sourcePackage
                      .readXml(name)
                      .findAllElements('w:instrText')
                      .map((e) => e.innerText),
                );
              }
            }
            for (final name in sourcePackage.partNames.where(
              (n) => n.startsWith('word/media/'),
            )) {
              expect(package.partBytes(name), sourcePackage.partBytes(name));
            }
            if (spec.$2 == 'review') {
              expect(DocxDocument(package).trackChanges, isTrue);
              List<String> originalChanges(XmlDocument document) =>
                  document.descendants
                      .whereType<XmlElement>()
                      .where(
                        (n) =>
                            n.name.local == 'ins' &&
                            n.getAttribute(
                                  'author',
                                  namespace: n.namespaceUri,
                                ) ==
                                'Fixture',
                      )
                      .map(
                        (n) =>
                            '${n.getAttribute('id', namespace: n.namespaceUri)}:${n.innerText}',
                      )
                      .toList()
                    ..sort();
              expect(
                originalChanges(xml),
                originalChanges(sourcePackage.readXml('word/document.xml')),
              );
              expect(
                package.readXml('word/comments.xml').innerText,
                contains('Bình luận tiếng Việt'),
              );
              expect(
                xml.descendants
                    .whereType<XmlElement>()
                    .where((n) => n.name.local == 'ins')
                    .length,
                greaterThanOrEqualTo(6),
              );
              expect(
                package.readXml(drawingPart).innerText,
                contains('long-ink'),
              );
            }
            for (final p in {1, pass}) {
              expect(
                text.split('EDIT-$p 😀').length - 1,
                {1, (spec.$1 / 2).ceil(), spec.$1}.length,
              );
            }
            final paragraphs = xml.descendants
                .whereType<XmlElement>()
                .where(DocxDocument.isWordParagraph)
                .toList();
            for (final pageIndex in {1, (spec.$1 / 2).ceil(), spec.$1}) {
              final marker = 'PAGE-${pageIndex.toString().padLeft(3, '0')}';
              final paragraph = paragraphs.singleWhere(
                (p) => p.innerText.contains(marker),
              );
              expect(paragraph.innerText, contains('EDIT-1 😀'));
              if (pass == 2) expect(paragraph.innerText, contains('EDIT-2 😀'));
            }

            // Full-DOCX draft roundtrip and Save As use the same candidate.
            final drafts = WordDraftStore(
              root: Directory('${root.path}/drafts'),
            );
            await drafts.write(
              documentId: 'fixture',
              sourceHash: wordSourceHash(source),
              session: 'long',
              revision: pass,
              bytes: reopened,
            );
            final draft = await drafts.read('fixture', wordSourceHash(source));
            expect(draft.kind, WordDraftKind.available);
            final copy = await store.saveAs(
              SandboxFileService(root: Directory('${root.path}/copies')),
              bytes: reopened,
              name: 'copy-$pass',
            );
            expect(
              await File((copy.location as SandboxLocation).path).readAsBytes(),
              reopened,
            );
            measurements.add({
              ...stats.cast<String, dynamic>(),
              'pass': pass,
              'actualPages': browser!['actualPages'],
              'browserVersion': browser!['browserVersion'],
              'browserMs': browser!['browserMs'],
              'jsHeapUsed': browser!['heapUsed'],
              'saveAndChecksMs': watch.elapsedMilliseconds,
              'worker': controller.lastExportMetrics,
            });
            source = prepareDrawingDocument(reopened).bytes;
            await store.write(Uri.file(path), source);
            if (pass == 1 &&
                Platform.isLinux &&
                File('/usr/lib/libreoffice/program/soffice.bin').existsSync()) {
              const pdfService = WordPdfService();
              final beforePdf = sha256
                  .convert(await store.read(Uri.file(path)))
                  .toString();
              final pdf = await pdfService.convert(reopened);
              expect(validateWordPdf(pdf), spec.$1);
              await expectLater(
                pdfService.convert(Uint8List.fromList([0, 1])),
                throwsA(anything),
              );
              final cancelled = WordPdfCancellation()..cancel();
              await expectLater(
                pdfService.convert(reopened, cancellation: cancelled),
                throwsA(isA<WordPdfCancelled>()),
              );
              expect(
                sha256.convert(await store.read(Uri.file(path))).toString(),
                beforePdf,
              );
              measurements.last['pdfSuccessFailurePreCancelBeforeSecondSave'] =
                  true;
            }
          } finally {
            controller.dispose();
            await server.close();
          }
        }
        final report = Directory('/tmp/docx-save-improvements');
        await report.create(recursive: true);
        await File(
          '${report.path}/${spec.$1}-${spec.$2}.json',
        ).writeAsString(jsonEncode(measurements));
      },
      skip: !const bool.fromEnvironment('RUN_LONG_BINARY'),
      timeout: const Timeout(Duration(minutes: 5)),
    );
  }
}

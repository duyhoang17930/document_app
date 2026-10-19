import 'dart:convert';
import 'dart:io';
import 'package:document_app/engines/docx/src/docx_document.dart';
import 'package:document_app/engines/docx/src/docx_file_store.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/engines/docx/src/drawing/docx_drawing_codec.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_preview.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_object.dart';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';
import 'package:document_app/engines/docx/src/persistence/word_snapshot_builder.dart';
import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:document_app/engines/docx/src/web/offline_word_server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const input = String.fromEnvironment('PRIVATE_DOCX_SOURCE');
  const output = String.fromEnvironment('PRIVATE_DOCX_OUTPUT');
  test(
    'private DOCX: actual binary export, preservation, save and reopen twice',
    () async {
      final root = Directory(output);
      await root.create(recursive: true);
      const store = DocxFileStore();
      var source = prepareDrawingDocument(
        await store.read(File(input).uri),
      ).bytes;
      await File('${root.path}/prepared.docx').writeAsBytes(source);
      final reports = <Map<String, dynamic>>[];
      for (final pass
          in const bool.fromEnvironment('PRIVATE_UNEDITED') ? [0] : [1, 2]) {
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
            'tools/word_editor/tests/private-binary-client.mjs',
            server.uri.toString(),
            script,
            '$pass',
            '${root.path}/browser-error-$pass.txt',
          ]);
          if (run.exitCode != 0) throw StateError('private-browser-failed');
          browser = jsonDecode(run.stdout.toString()) as Map<String, dynamic>;
          for (final message in browser!['messages'] as List) {
            if (message['type'] == 'exportDone') {
              final raw = controller.exportInbox.completed(
                message['id'] as int,
                message['bytes'] as int,
                message['sha256'] as String,
              );
              await raw.copy('${root.path}/raw-$pass.docx');
            }
            controller.receive(jsonEncode(message));
          }
        }, exportBase: server.uri);
        try {
          final ink =
              prepareDrawingDocument(source).ink ??
              '{"version":1,"strokes":[]}';
          final result = await controller.exportDocument(
            edits: WordSnapshotEdits(
              ink,
              await renderDrawingPreviews(ink),
              readDrawingObjectSources(source),
              {'private-diagnostic': pass},
            ),
          );
          final hash = wordSourceHash(source);
          final drafts = WordDraftStore(root: Directory('${root.path}/drafts'));
          await drafts.write(
            documentId: 'local-diagnostic',
            sourceHash: hash,
            session: 'diagnostic',
            revision: pass,
            bytes: result.bytes,
          );
          final draft = await drafts.read(
            'local-diagnostic',
            hash,
            sourceBytes: source,
          );
          expect(draft.kind, WordDraftKind.available);
          expect(draft.revision, pass);
          expect(
            validatedDocxPackage(draft.bytes!)
                    .readXml('word/document.xml')
                    .findAllElements('w:t')
                    .map((e) => e.innerText)
                    .join() ==
                validatedDocxPackage(result.bytes)
                    .readXml('word/document.xml')
                    .findAllElements('w:t')
                    .map((e) => e.innerText)
                    .join(),
            isTrue,
            reason: 'Recovered draft did not contain the current snapshot',
          );
          expect(controller.isDirty, pass != 0);
          final copy = File('${root.path}/copy-$pass.docx');
          await store.write(copy.uri, result.bytes);
          expect(controller.isDirty, pass != 0);
          final target = File('${root.path}/saved-$pass.docx');
          await store.write(target.uri, result.bytes);
          final reopened = await store.read(target.uri);
          final xml = validatedDocxPackage(
            reopened,
          ).readXml('word/document.xml');
          final package = validatedDocxPackage(reopened),
              original = validatedDocxPackage(source);
          final originalXml = original.readXml('word/document.xml');
          final textBefore = originalXml
              .findAllElements('w:t')
              .map((e) => e.innerText)
              .join();
          final textAfter = xml
              .findAllElements('w:t')
              .map((e) => e.innerText)
              .join()
              .replaceAll(RegExp('DOCX-LOCAL-$pass-[0-2] '), '');
          expect(
            textAfter == textBefore,
            isTrue,
            reason: 'Non-edited main-story text changed',
          );
          for (final name in original.partNames.where(
            (n) =>
                n.startsWith('word/media/') ||
                n.startsWith('word/embeddings/') ||
                n.startsWith('customXml/'),
          )) {
            expect(
              package.partBytes(name),
              original.partBytes(name),
              reason: 'Opaque/media bytes changed',
            );
          }
          for (final type in ['tbl', 'tr', 'tc', 'sectPr']) {
            expect(
              xml.findAllElements('w:$type').length,
              originalXml.findAllElements('w:$type').length,
            );
          }
          List<String> bookmarks(XmlDocument xml, String type) =>
              xml
                  .findAllElements('w:$type')
                  .map(
                    (e) =>
                        '${e.getAttribute('w:id')}:${e.getAttribute('w:name')}',
                  )
                  .toList()
                ..sort();
          expect(
            bookmarks(xml, 'bookmarkStart'),
            bookmarks(originalXml, 'bookmarkStart'),
          );
          expect(
            bookmarks(xml, 'bookmarkEnd'),
            bookmarks(originalXml, 'bookmarkEnd'),
          );
          Map<String, int> instructions(XmlDocument xml) {
            final counts = <String, int>{};
            for (final value in [
              ...xml.findAllElements('w:instrText').map((e) => e.innerText),
              ...xml
                  .findAllElements('w:fldSimple')
                  .map((e) => e.getAttribute('w:instr')!),
            ]) {
              counts.update(value, (n) => n + 1, ifAbsent: () => 1);
            }
            return counts;
          }

          expect(instructions(xml), instructions(originalXml));
          controller.markSaved(result.revision);
          expect(controller.isDirty, isFalse);
          for (var edit = 1; edit <= pass; edit++) {
            for (var position = 0; position < 3; position++) {
              expect(xml.innerText, contains('DOCX-LOCAL-$edit-$position'));
            }
          }
          reports.add({
            'pass': pass,
            'actualPages': browser!['actualPages'],
            'selected': browser!['selected'],
            'outputBytes': reopened.length,
            'metrics': controller.lastExportMetrics,
            'status': 'passed',
            'fidelity': {
              'unmodifiedMainText': true,
              'tableAndSectionCounts': true,
              'bookmarkIdentities': true,
              'fieldInstructions': true,
              'mediaAndOpaqueBytes': true,
              'draftRecovery': true,
              'saveAs': true,
            },
          });
          await File(
            '${root.path}/results.json',
          ).writeAsString(jsonEncode(reports));
          source = prepareDrawingDocument(reopened).bytes;
        } catch (error, stack) {
          // Original details stay in the private diagnostic directory only.
          await File(
            '${root.path}/original-error-$pass.txt',
          ).writeAsString('$error\n$stack');
          final failure = error is WordSnapshotFailure ? error : null;
          reports.add({
            'pass': pass,
            'actualPages': browser?['actualPages'],
            'modelStats': browser?['modelStats'],
            'status': 'failed',
            'phase': failure?.phase,
            'code': failure?.failureCode,
            if (failure?.preservationFailure != null)
              ...failure!.preservationFailure!.diagnostic,
          });
          await File(
            '${root.path}/results.json',
          ).writeAsString(jsonEncode(reports));
          throw StateError(
            'private diagnostic failed: ${failure?.phase}/${failure?.failureCode}',
          );
        } finally {
          controller.dispose();
          await server.close();
        }
      }
    },
    skip: input.isEmpty || output.isEmpty,
    timeout: const Timeout(Duration(minutes: 6)),
  );
}

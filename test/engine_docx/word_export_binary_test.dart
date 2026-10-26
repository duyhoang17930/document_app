import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:document_app/engines/docx/src/web/offline_word_server.dart';
import 'package:document_app/engines/docx/src/persistence/word_snapshot_builder.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';
import 'package:document_app/engines/docx/src/docx_document.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'docx_export_preserver_test.dart' as fixtures;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Exercise real loopback sockets rather than Flutter widget HTTP stubs.
  HttpOverrides.global = null;
  late OfflineWordController controller;
  late OfflineWordServer server;
  late HttpClient client;
  final bytes = LocalDocumentFactory.docx(text: 'Tiếng Việt giữ nội dung 😀');
  setUp(() async {
    controller = OfflineWordController(sourceBytes: bytes);
    server = OfflineWordServer(bytes, exports: controller.exportInbox);
    await server.start();
    client = HttpClient();
    controller.receive('{"type":"ready"}');
  });
  tearDown(() async {
    controller.dispose();
    client.close(force: true);
    await server.close();
  });

  test(
    'editor assets use stable cacheable URLs while document bytes stay no-store',
    () async {
      await OfflineWordServer.retainForApp();
      addTearDown(OfflineWordServer.releaseForApp);

      final indexResponse = await client
          .getUrl(server.uri)
          .then((r) => r.close());
      expect(indexResponse.statusCode, HttpStatus.ok);
      expect(indexResponse.headers.value('cache-control'), 'no-store');
      final index = await utf8.decoder.bind(indexResponse).join();
      expect(index, contains('src="/assets/index.js"'));

      final assetUri = server.uri.resolve('/assets/fonts.js');
      final assetResponse = await client
          .getUrl(assetUri)
          .then((r) => r.close());
      expect(assetResponse.statusCode, HttpStatus.ok);
      expect(
        assetResponse.headers.value('cache-control'),
        contains('max-age=31536000'),
      );
      await assetResponse.drain<void>();

      final documentUri = server.uri.resolve('document.docx');
      final documentResponse = await client
          .getUrl(documentUri)
          .then((r) => r.close());
      expect(documentResponse.statusCode, HttpStatus.ok);
      expect(documentResponse.headers.value('cache-control'), 'no-store');
      expect(
        await documentResponse.fold<List<int>>(
          [],
          (all, chunk) => all..addAll(chunk),
        ),
        bytes,
      );

      final next = OfflineWordServer(bytes);
      await next.start();
      expect(next.uri.authority, server.uri.authority);
      await next.close();
    },
  );

  Future<HttpClientResponse> upload(
    int id, {
    String? session,
    String? origin,
    String? checksum,
    int? declaredLength,
  }) async {
    final request = await client.postUrl(server.uri.resolve('export-$id'));
    request.contentLength = bytes.length;
    request.headers.set('origin', origin ?? server.uri.origin);
    request.headers.set(
      'x-word-session',
      session ?? controller.exportInbox.session,
    );
    request.headers.set('x-word-bytes', declaredLength ?? bytes.length);
    request.headers.set(
      'x-word-sha256',
      checksum ?? sha256.convert(bytes).toString(),
    );
    // Real streamed request, not an invocation of the inbox's internal method.
    for (var start = 0; start < bytes.length; start += 137) {
      request.add(bytes.sublist(start, (start + 137).clamp(0, bytes.length)));
      await request.flush();
    }
    return request.close();
  }

  test(
    'binary HTTP upload verifies bytes/checksum, is one-use, cleans staging',
    () async {
      controller.exportInbox.begin(42);
      final response = await upload(42);
      expect(response.statusCode, 200);
      final receipt =
          jsonDecode(await utf8.decoder.bind(response).join()) as Map;
      final file = controller.exportInbox.completed(
        42,
        bytes.length,
        receipt['sha256'] as String,
      );
      expect(await file.readAsBytes(), bytes);
      final duplicate = await upload(42);
      expect(duplicate.statusCode, 403);
      await duplicate.drain<void>();
      await controller.exportInbox.release(42);
      expect(await file.exists(), false);
    },
  );

  for (final invalid in ['session', 'origin', 'checksum', 'length', 'stale']) {
    test(
      'binary rejects $invalid without a completed candidate; retry works',
      () async {
        controller.exportInbox.begin(1);
        final response = await upload(
          invalid == 'stale' ? 2 : 1,
          session: invalid == 'session' ? 'wrong' : null,
          origin: invalid == 'origin' ? 'https://external.invalid' : null,
          checksum: invalid == 'checksum' ? '0' * 64 : null,
          declaredLength: invalid == 'length' ? bytes.length + 1 : null,
        );
        expect(response.statusCode, isNot(200));
        await response.drain<void>();
        expect(
          () => controller.exportInbox.completed(
            1,
            bytes.length,
            sha256.convert(bytes).toString(),
          ),
          throwsStateError,
        );
        await controller.exportInbox.release(1);
        controller.exportInbox.begin(3);
        final retry = await upload(3);
        expect(retry.statusCode, 200);
        await retry.drain<void>();
      },
    );
  }

  test(
    'controller imports binary candidate, uses bounded worker, not a hanging platform future',
    () async {
      final started = Completer<void>();
      controller.attach((script) async {
        final match = RegExp(r'exportDocument\((\d+),').firstMatch(script)!;
        final id = int.parse(match[1]!);
        final response = await upload(id);
        final receipt =
            jsonDecode(await utf8.decoder.bind(response).join()) as Map;
        controller.receive(
          jsonEncode({
            'type': 'exportDone',
            ...receipt,
            'session': controller.exportInbox.session,
            'revision': 0,
          }),
        );
        controller.receive(
          jsonEncode({
            'type': 'exportSettled',
            'id': id,
            'session': controller.exportInbox.session,
          }),
        );
        started.complete();
        await Completer<void>()
            .future; // Platform future is never awaited by export.
      }, exportBase: server.uri);
      final exported = await controller.exportDocument().timeout(
        const Duration(seconds: 5),
      );
      await started.future;
      validateDocxBytes(exported.bytes);
      expect(controller.lastExportMetrics!['zipEncodes'], 1);
      expect(controller.isExporting, false);
    },
  );

  test(
    'timeout cannot start another JS exporter until authoritative settle',
    () async {
      var starts = 0;
      controller.attach((script) async {
        if (script.contains('exportDocument')) starts++;
      }, exportBase: server.uri);
      await expectLater(
        controller.exportDocument(
          responseTimeout: const Duration(milliseconds: 20),
        ),
        throwsA(isA<TimeoutException>()),
      );
      await expectLater(controller.exportDocument(), throwsStateError);
      expect(starts, 1);
      controller.receive(
        jsonEncode({'type': 'exportSettled', 'id': 1, 'session': 'wrong'}),
      );
      await expectLater(controller.exportDocument(), throwsStateError);
      controller.receive(
        jsonEncode({
          'type': 'exportSettled',
          'id': 1,
          'session': controller.exportInbox.session,
        }),
      );
      await expectLater(
        controller.exportDocument(
          responseTimeout: const Duration(milliseconds: 20),
        ),
        throwsA(isA<TimeoutException>()),
      );
      expect(starts, 2);
    },
  );

  test(
    'worker errors retain cause and do not return stale source bytes',
    () async {
      await expectLater(
        runWordSnapshot(
          WordSnapshotInput(bytes: bytes.sublist(0, 2), source: bytes),
        ),
        throwsA(
          isA<WordSnapshotFailure>().having(
            (e) => e.phase,
            'phase',
            'input-validation',
          ),
        ),
      );
      final retry = await runWordSnapshot(WordSnapshotInput(bytes: bytes));
      expect(retry.bytes, bytes);
    },
  );
  test(
    'final validation follows restoration of an omitted opaque target',
    () async {
      final original = fixtures.package('Before');
      final projection = OoxmlPackage.open(fixtures.package('After'));
      projection.removePart('custom/opaque.bin');
      final result = await runWordSnapshot(
        WordSnapshotInput(bytes: projection.encode(), source: original),
      );
      final restored = validatedDocxPackage(result.bytes);
      expect(restored.partBytes('custom/opaque.bin'), [0, 255, 128, 42]);
      expect(restored.readXml('word/document.xml').innerText, 'After');
    },
  );
  test(
    'snapshot metadata is captured at serialize boundary; later typing stays dirty',
    () async {
      var capturedAt = -1;
      controller.attach((script) async {
        final id = int.parse(
          RegExp(r'exportDocument\((\d+),').firstMatch(script)![1]!,
        );
        controller.receive('{"type":"changed","revision":1}');
        controller.receive(
          '{"type":"reviewState","state":{"tracking":true,"changes":[],"comments":[]}}',
        );
        controller.receive(
          jsonEncode({
            'type': 'exportPhase',
            'id': id,
            'phase': 'serialize',
            'revision': 1,
          }),
        );
        final response = await upload(id);
        final receipt =
            jsonDecode(await utf8.decoder.bind(response).join()) as Map;
        controller.receive('{"type":"changed","revision":2}');
        controller.receive(
          '{"type":"reviewState","state":{"tracking":false,"changes":[],"comments":[]}}',
        );
        controller.receive(
          jsonEncode({
            'type': 'exportDone',
            ...receipt,
            'session': controller.exportInbox.session,
            'revision': 1,
          }),
        );
        controller.receive(
          jsonEncode({
            'type': 'exportSettled',
            'id': id,
            'session': controller.exportInbox.session,
          }),
        );
      }, exportBase: server.uri);
      final exported = await controller.exportDocument(
        captureEdits: (revision) async {
          capturedAt = controller.revision;
          expect(revision, 1);
          return WordSnapshotEdits('{"version":1,"strokes":[]}', [], {}, {
            'boundary': capturedAt,
          });
        },
      );
      expect(capturedAt, 1);
      final package = validatedDocxPackage(exported.bytes);
      expect(DocxDocument(package).trackChanges, isTrue);
      expect(
        package.readXml('word/document-app-save.xml').innerText,
        contains('"boundary":1'),
      );
      controller.markSaved(exported.revision);
      expect(controller.isDirty, true);
    },
  );
  test('immutable baseline is staged once and removed on close', () async {
    final path = await controller.exportInbox.stageSource(bytes);
    expect(await File(path).readAsBytes(), bytes);
    expect(await controller.exportInbox.stageSource([0, 1]), path);
    expect(await File(path).readAsBytes(), bytes);
    await controller.exportInbox.close();
    expect(await File(path).exists(), false);
    await expectLater(
      controller.exportInbox.stageSource(bytes),
      throwsStateError,
    );
  });
  test(
    'upload root error and phase reach caller; traces exclude session capability and content',
    () async {
      final phases = <String>[];
      controller.attach((script) async {
        final id = int.parse(
          RegExp(r'exportDocument\((\d+),').firstMatch(script)![1]!,
        );
        final response = await upload(id, checksum: '0' * 64);
        expect(response.statusCode, 400);
        await response.drain<void>();
        controller.receive(
          jsonEncode({
            'type': 'exportError',
            'id': id,
            'message': 'upload rejected',
          }),
        );
        controller.receive(
          jsonEncode({
            'type': 'exportSettled',
            'id': id,
            'session': controller.exportInbox.session,
          }),
        );
      }, exportBase: server.uri);
      await expectLater(
        controller.exportDocument(onPhase: phases.add),
        throwsFormatException,
      );
      expect(phases, contains('transport-checksum'));
      expect(controller.isExporting, false);
      final trace = jsonEncode([
        controller.exportTrace,
        controller.exportInbox.trace,
      ]);
      expect(trace, contains(controller.diagnosticSession));
      expect(trace, isNot(contains(controller.exportInbox.session)));
      expect(trace, isNot(contains('Tiếng Việt')));
    },
  );
}

import 'dart:async';
import 'dart:convert';

import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter_test/flutter_test.dart';

int requestId(String script) =>
    int.parse(RegExp(r'\((\d+)\)').firstMatch(script)!.group(1)!);

void respond(
  OfflineWordController controller,
  int id,
  List<int> bytes, {
  int revision = 1,
}) {
  controller.receive(
    jsonEncode({
      'type': 'exportChunk',
      'id': id,
      'content': base64Encode(bytes),
    }),
  );
  controller.receive(
    jsonEncode({'type': 'exportDone', 'id': id, 'revision': revision}),
  );
}

void main() {
  late OfflineWordController controller;
  var disposed = false;
  setUp(() {
    disposed = false;
    controller = OfflineWordController();
    controller.receive('{"type":"ready"}');
    controller.receive('{"type":"changed","revision":1}');
  });
  tearDown(() {
    if (!disposed) controller.dispose();
  });

  test('closing during export cancels it and ignores late messages', () async {
    final entered = Completer<void>();
    controller.attach((_) async => entered.complete());
    final rejected = expectLater(controller.exportDocument(), throwsStateError);
    await entered.future;
    controller.dispose();
    disposed = true;
    controller.receive('{"type":"changed","revision":9}');
    controller.markSaved(9);
    await rejected;
  });

  test(
    'empty or corrupt export fails without marking changes saved; retry works',
    () async {
      for (final bytes in [
        <int>[],
        <int>[80, 75],
      ]) {
        controller.attach(
          (script) async => respond(controller, requestId(script), bytes),
        );
        await expectLater(controller.exportDocument(), throwsA(anything));
        expect(controller.isDirty, isTrue);
      }
      final valid = LocalDocumentFactory.docx(text: 'Retry');
      controller.attach(
        (script) async => respond(controller, requestId(script), valid),
      );
      final exported = await controller.exportDocument();
      expect(exported.bytes, valid);
      expect(controller.isDirty, isTrue); // Export is not a storage commit.
      controller.markSaved(exported.revision);
      expect(controller.isDirty, isFalse);
    },
  );

  test(
    'malformed export response fails immediately and permits retry',
    () async {
      controller.attach((script) async {
        controller.receive(
          jsonEncode({
            'type': 'exportChunk',
            'id': requestId(script),
            'content': '%%%invalid',
          }),
        );
        controller.receive(
          jsonEncode({
            'type': 'exportDone',
            'id': requestId(script),
            'revision': 1,
          }),
        );
      });
      await expectLater(
        controller.exportDocument().timeout(const Duration(seconds: 2)),
        throwsFormatException,
      );
      final valid = LocalDocumentFactory.docx();
      controller.attach(
        (script) async => respond(controller, requestId(script), valid),
      );
      expect((await controller.exportDocument()).bytes, valid);
    },
  );

  test(
    'JavaScript failure releases export state and keeps edits dirty',
    () async {
      controller.attach((_) async => throw StateError('WebView unavailable'));
      await expectLater(controller.exportDocument(), throwsStateError);
      expect(controller.isDirty, isTrue);
      controller.attach(
        (script) async =>
            respond(controller, requestId(script), LocalDocumentFactory.docx()),
      );
      expect((await controller.exportDocument()).bytes, isNotEmpty);
    },
  );

  test(
    'concurrent export is rejected while first request is still processing',
    () async {
      final entered = Completer<void>();
      final release = Completer<void>();
      controller.attach((script) async {
        respond(controller, requestId(script), LocalDocumentFactory.docx());
        entered.complete();
        await release.future;
      });
      final first = controller.exportDocument();
      await entered.future;
      await expectLater(controller.exportDocument(), throwsStateError);
      release.complete();
      expect((await first).bytes, isNotEmpty);
    },
  );

  test(
    'stale responses are ignored and an old commit cannot undo a newer commit',
    () async {
      controller.attach((script) async {
        respond(controller, requestId(script) - 1, [80, 75]);
        respond(
          controller,
          requestId(script),
          LocalDocumentFactory.docx(),
          revision: 1,
        );
        controller.receive('{"type":"changed","revision":2}');
      });
      final result = await controller.exportDocument();
      controller.markSaved(2);
      controller.markSaved(result.revision);
      expect(controller.isDirty, isFalse);
    },
  );
}

import 'dart:convert';

import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'ink set before ready is sent to the page and resynced after reload',
    () async {
      final controller = OfflineWordController();
      addTearDown(controller.dispose);
      final scripts = <String>[];
      controller.attach((script) async {
        scripts.add(script);
      });
      controller.setDrawingInk('{"version":1,"strokes":[]}');
      expect(scripts, isEmpty);
      controller.receive('{"type":"ready"}');
      expect(scripts.single, contains('window.wordEditor.setDrawingInk('));
      controller.setDrawingInk('{"version":1,"strokes":[]}');
      expect(scripts.length, 1);
      controller.receive('{"type":"ready"}');
      expect(scripts.length, 2);
      expect(controller.isDirty, isFalse);
    },
  );
  test('many edits notify only for visible state changes', () {
    final controller = OfflineWordController();
    addTearDown(controller.dispose);
    var notifications = 0;
    controller.addListener(() => notifications++);
    controller.receive('{"type":"ready"}');
    for (var revision = 1; revision <= 1000; revision++) {
      controller.receive(jsonEncode({'type': 'changed', 'revision': revision}));
    }
    expect(notifications, 2); // ready and clean -> dirty
    expect(controller.isDirty, isTrue);
    controller.markSaved(1000);
    expect(controller.isDirty, isFalse);
    expect(notifications, 3);
    controller.markSaved(1000);
    expect(notifications, 3);
    controller.receive('{"type":"changed","revision":1001}');
    expect(notifications, 4);
  });

  test('saving an older export keeps newer typing dirty', () async {
    final bytes = LocalDocumentFactory.docx(text: 'Saved snapshot');
    final controller = OfflineWordController();
    addTearDown(controller.dispose);
    controller.receive('{"type":"ready"}');
    controller.receive('{"type":"changed","revision":1}');
    controller.attach((script) async {
      final id = int.parse(RegExp(r'\((\d+)\)').firstMatch(script)!.group(1)!);
      controller.receive(
        jsonEncode({
          'type': 'exportChunk',
          'id': id,
          'content': base64Encode(bytes),
        }),
      );
      controller.receive('{"type":"changed","revision":2}');
      controller.receive(
        jsonEncode({'type': 'exportDone', 'id': id, 'revision': 1}),
      );
    });
    final export = await controller.exportDocument();
    expect(export.bytes, bytes);
    controller.markSaved(export.revision);
    expect(controller.isDirty, isTrue);
    controller.markSaved(2);
    expect(controller.isDirty, isFalse);
  });

  test(
    'selection text requests stay independent of export IDs and do not dirty document',
    () async {
      final controller = OfflineWordController();
      addTearDown(controller.dispose);
      controller.receive('{"type":"ready"}');
      controller.attach((script) async {
        final id = int.parse(
          RegExp(r'\((\d+)\)').firstMatch(script)!.group(1)!,
        );
        controller.receive(
          jsonEncode({'type': 'selectionText', 'id': id, 'text': 'selected'}),
        );
      });
      expect(await controller.selectionText(), 'selected');
      expect(await controller.selectionText(), 'selected');
      expect(controller.isDirty, isFalse);
    },
  );
}

import 'dart:convert';

import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
    final controller = OfflineWordController();
    addTearDown(controller.dispose);
    controller.receive('{"type":"ready"}');
    controller.receive('{"type":"changed","revision":1}');
    controller.attach((script) async {
      final id = int.parse(RegExp(r'\((\d+)\)').firstMatch(script)!.group(1)!);
      controller.receive(jsonEncode({
        'type': 'exportChunk', 'id': id, 'content': base64Encode([80, 75]),
      }));
      controller.receive('{"type":"changed","revision":2}');
      controller.receive(jsonEncode({'type': 'exportDone', 'id': id, 'revision': 1}));
    });
    final export = await controller.exportDocument();
    expect(export.bytes, [80, 75]);
    controller.markSaved(export.revision);
    expect(controller.isDirty, isTrue);
    controller.markSaved(2);
    expect(controller.isDirty, isFalse);
  });
}
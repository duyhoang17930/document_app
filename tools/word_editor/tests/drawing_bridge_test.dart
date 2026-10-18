import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/engines/docx/src/drawing/docx_drawing_codec.dart';
import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';

void main() {
  test(
    'prepare or preserve a drawing document through the native bridge',
    () async {
      const source = String.fromEnvironment('INK_SOURCE');
      const output = String.fromEnvironment('INK_OUTPUT');
      const raw = String.fromEnvironment('INK_RAW');
      final prepared = prepareDrawingDocument(await File(source).readAsBytes());
      if (raw.isEmpty) {
        await File(output).writeAsBytes(prepared.bytes);
        return;
      }
      final controller = OfflineWordController(sourceBytes: prepared.bytes);
      addTearDown(controller.dispose);
      controller.receive('{"type":"ready"}');
      final bytes = await File(raw).readAsBytes();
      controller.attach((script) async {
        final id = int.parse(
          RegExp(r'\((\d+)\)').firstMatch(script)!.group(1)!,
        );
        controller.receive(
          jsonEncode({
            'type': 'exportChunk',
            'id': id,
            'content': base64Encode(bytes),
          }),
        );
        controller.receive(
          jsonEncode({'type': 'exportDone', 'id': id, 'revision': 1}),
        );
      });
      final export = await controller.exportDocument();
      validateDocxBytes(export.bytes);
      await File(output).writeAsBytes(export.bytes);
    },
  );
}

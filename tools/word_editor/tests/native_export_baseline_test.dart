import 'dart:convert';
import 'dart:io';

import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';
import 'package:document_app/engines/docx/src/docx_file_store.dart';
import 'package:document_app/engines/docx/src/drawing/docx_drawing_codec.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_object.dart';

// Baseline benchmark harness. Copy this file over native_export_test.dart in
// an isolated f99d32b checkout; it emulates the old preserve/tracking/drawing/
// stamp/atomic pipeline using only APIs present at that revision.
void main() {
  test('preserve the browser export through the native bridge', () async {
    const sourcePath = String.fromEnvironment('DOCX_SOURCE');
    const exportPath = String.fromEnvironment('DOCX_EXPORT');
    const resultPath = String.fromEnvironment('DOCX_RESULT');
    final source = await File(sourcePath).readAsBytes();
    final controller = OfflineWordController(sourceBytes: source);
    addTearDown(controller.dispose);
    final exported = await File(exportPath).readAsBytes();
    controller.receive('{"type":"ready"}');
    const reviewTracking = String.fromEnvironment('DOCX_REVIEW_TRACKING');
    if (reviewTracking.isNotEmpty) {
      controller.receive(
        jsonEncode({
          'type': 'reviewState',
          'state': {
            'tracking': reviewTracking == 'true',
            'changes': [],
            'comments': [],
          },
        }),
      );
    }
    controller.attach((script) async {
      final id = int.parse(RegExp(r'\((\d+)\)').firstMatch(script)!.group(1)!);
      const chunkSize = 36 * 1024;
      for (var i = 0; i < exported.length; i += chunkSize) {
        final end = (i + chunkSize).clamp(0, exported.length);
        controller.receive(
          jsonEncode({
            'type': 'exportChunk',
            'id': id,
            'content': base64Encode(exported.sublist(i, end)),
          }),
        );
      }
      controller.receive(
        jsonEncode({'type': 'exportDone', 'id': id, 'revision': 1}),
      );
    });
    final pipelineWatch = Stopwatch()..start();
    late WordExport result;
    try {
      result = await controller.exportDocument();
    } finally {
      await File(
        '$resultPath.trace.json',
      ).writeAsString(jsonEncode(controller.exportTrace));
    }
    if (const bool.fromEnvironment('FULL_WORD_SAVE')) {
      final withInk = encodeDrawingDocument((
        result.bytes,
        '{"version":1,"strokes":[]}',
        [],
      ));
      final bytes = writeDrawingObjectSources((
        withInk,
        readDrawingObjectSources(source),
      ));
      final stamped = stampWordSnapshot((bytes, {'fixture': 1}));
      await const DocxFileStore().write(Uri.file(resultPath), stamped);
    } else {
      await File(resultPath).writeAsBytes(result.bytes);
    }
    await File('$resultPath.timing.json').writeAsString(
      jsonEncode({'pipelineMs': pipelineWatch.elapsedMilliseconds}),
    );
    expect(result.revision, 1);
  });
}

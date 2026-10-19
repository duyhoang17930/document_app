import 'dart:convert';
import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'review commands safely encode user input and view state does not dirty document',
    () async {
      final controller = OfflineWordController();
      addTearDown(controller.dispose);
      controller.receive('{"type":"ready"}');
      late String executed;
      controller.attach((script) async {
        executed = script;
        final id = int.parse(RegExp(r'\((\d+),').firstMatch(script)!.group(1)!);
        controller.receive(
          jsonEncode({'type': 'reviewResult', 'id': id, 'success': true}),
        );
      });
      const text = '"; alert(1); // Xin chào\n& <x>';
      expect(await controller.reviewAction('comment', {'text': text}), isTrue);
      expect(executed, contains(jsonEncode(text)));
      controller.receive(
        jsonEncode({
          'type': 'reviewState',
          'state': {
            'tracking': true,
            'showChanges': false,
            'author': 'B',
            'comments': [
              {'id': '1', 'kind': 'comment', 'author': 'B', 'text': text},
            ],
            'changes': [],
          },
        }),
      );
      expect(controller.reviewState.comments.single.text, text);
      expect(controller.reviewState.showChanges, isFalse);
      expect(controller.isDirty, isFalse);
    },
  );

  test(
    'tracking preference is exported to settings and survives reopen',
    () async {
      final bytes = LocalDocumentFactory.docx(text: 'Original');
      final controller = OfflineWordController(sourceBytes: bytes);
      addTearDown(controller.dispose);
      controller.receive('{"type":"ready"}');
      controller.receive(
        '{"type":"reviewState","state":{"tracking":true,"comments":[],"changes":[]}}',
      );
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
          jsonEncode({'type': 'exportDone', 'id': id, 'revision': 0}),
        );
      });
      final result = await controller.exportDocument();
      expect(
        DocxDocument(OoxmlPackage.open(result.bytes)).trackChanges,
        isTrue,
      );
    },
  );

  test('closing completes pending review requests with error', () async {
    final controller = OfflineWordController();
    controller.receive('{"type":"ready"}');
    controller.attach((_) async {});
    final pending = controller.reviewAction('refresh');
    final check = expectLater(pending, throwsStateError);
    controller.dispose();
    await check;
  });
}

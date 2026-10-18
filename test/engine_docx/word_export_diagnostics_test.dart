import 'dart:convert';

import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter_test/flutter_test.dart';

import 'word_export_failure_test.dart' show requestId, respond;

void main() {
  test(
    'trace records the first failing phase and releases the export lock',
    () async {
      final controller = OfflineWordController();
      addTearDown(controller.dispose);
      controller.receive('{"type":"ready"}');
      controller.attach((script) async {
        final id = requestId(script);
        controller.receive(
          jsonEncode({'type': 'exportPhase', 'id': id, 'phase': 'serialize'}),
        );
        controller.receive(
          jsonEncode({
            'type': 'exportError',
            'id': id,
            'message': 'PRIVATE-DOCUMENT-SECRET',
          }),
        );
      });
      await expectLater(controller.exportDocument(), throwsStateError);
      expect(controller.isExporting, isFalse);
      final failure = controller.exportTrace.firstWhere(
        (e) => e['state'] == 'failed',
      );
      expect(failure['requestId'], 1);
      expect(failure['phase'], 'serialize');
      expect(failure['exceptionType'], 'StateError');
      expect(failure['elapsedMs'], isA<int>());
      expect(
        jsonEncode(controller.exportTrace),
        isNot(contains('PRIVATE-DOCUMENT-SECRET')),
      );
      expect(controller.exportTrace.last['locked'], isFalse);
      controller.attach((script) async {
        final id = requestId(script);
        controller.receive('{"type":"exportPhase","id":1,"phase":"serialize"}');
        respond(controller, id, LocalDocumentFactory.docx(text: 'New state'));
      });
      await controller.exportDocument();
      expect(controller.exportTrace.last['requestId'], 2);
      expect(controller.exportTrace.last['phase'], 'completed');
      expect(controller.isExporting, isFalse);
    },
  );

  test(
    'trace remains bounded across repeated saves without storing document bytes',
    () async {
      final controller = OfflineWordController();
      addTearDown(controller.dispose);
      controller.receive('{"type":"ready"}');
      final bytes = LocalDocumentFactory.docx(text: 'PRIVATE-SNAPSHOT-TEXT');
      controller.attach(
        (script) async => respond(controller, requestId(script), bytes),
      );
      for (var i = 0; i < 15; i++) {
        await controller.exportDocument();
      }
      expect(controller.exportTrace.length, 64);
      expect(
        jsonEncode(controller.exportTrace),
        isNot(contains('PRIVATE-SNAPSHOT-TEXT')),
      );
      expect(controller.exportTrace.last['requestId'], 15);
    },
  );
}

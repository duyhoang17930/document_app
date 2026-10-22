import 'dart:convert';
import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'view blocks mutation bridge; acknowledged mode changes carry current epoch without dirtying',
    () async {
      final c = OfflineWordController(initiallyEditing: false);
      addTearDown(c.dispose);
      c.receive('{"type":"ready"}');
      final commands = <String>[];
      c.attach((script) async {
        commands.add(script);
        final match = RegExp(
          r'setEditing\((\d+),(true|false),(\d+)\)',
        ).firstMatch(script);
        if (match != null) {
          c.receive(
            jsonEncode({
              'type': 'modeResult',
              'id': int.parse(match[1]!),
              'success': true,
              'editable': match[2] == 'true',
              'epoch': int.parse(match[3]!),
            }),
          );
        }
      });
      c.insertText('blocked');
      c.toggleBold();
      c.paste('blocked');
      c.undo();
      expect(await c.mediaAction('insertTable'), isFalse);
      expect(await c.reviewAction('tracking', {'enabled': true}), isFalse);
      expect(commands, isEmpty);
      expect(await c.setEditing(true), isTrue);
      c.insertText('allowed');
      expect(commands.last, contains('mutate(1,"insertText"'));
      expect(c.isDirty, isFalse);
      expect(await c.setEditing(false), isTrue);
      final count = commands.length;
      c.redo();
      c.cut();
      c.deleteSelection();
      expect(commands.length, count);
      expect(c.isDirty, isFalse);
      expect(await c.setEditing(true), isTrue);
      c.toggleBold();
      expect(commands.last, contains('mutate(3,"toggleBold"'));
    },
  );
  test(
    'composition rejection retains editing and disposal settles outstanding mode request',
    () async {
      final c = OfflineWordController();
      c.receive('{"type":"ready"}');
      c.attach((script) async {
        final m = RegExp(r'setEditing\((\d+)').firstMatch(script)!;
        c.receive(
          jsonEncode({
            'type': 'modeResult',
            'id': int.parse(m[1]!),
            'success': false,
          }),
        );
      });
      expect(await c.setEditing(false), isFalse);
      expect(c.editing, isTrue);
      expect(c.isDirty, isFalse);
      c.attach((_) async {});
      final changing = c.setEditing(false);
      c.dispose();
      expect(await changing, isFalse);
    },
  );
}

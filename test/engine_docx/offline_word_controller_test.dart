import 'dart:convert';

import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'selection clipboard uses the device clipboard and refuses changes in Preview',
    () async {
      var clipboard = '';
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = (call.arguments as Map)['text'] as String;
          }
          if (call.method == 'Clipboard.getData') return {'text': clipboard};
          return null;
        },
      );
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final scripts = <String>[];
      final controller = OfflineWordController();
      controller.attach((script) async => scripts.add(script));
      controller.receive('{"type":"ready"}');
      addTearDown(controller.dispose);
      controller.receive(
        jsonEncode({
          'type': 'selectionClipboard',
          'id': 1,
          'action': 'cut',
          'text': 'Một ký tự ế',
        }),
      );
      await Future<void>.delayed(Duration.zero);
      expect(clipboard, 'Một ký tự ế');
      expect(
        scripts.last,
        'window.wordEditor.completeSelectionClipboard(1,"",true)',
      );
      controller.receive(
        '{"type":"selectionClipboard","id":2,"action":"paste"}',
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        scripts.last,
        'window.wordEditor.completeSelectionClipboard(2,${jsonEncode(clipboard)},true)',
      );
      final preview = OfflineWordController(initiallyEditing: false);
      preview.attach((script) async => scripts.add(script));
      preview.receive('{"type":"ready"}');
      addTearDown(preview.dispose);
      preview.receive(
        '{"type":"selectionClipboard","id":3,"action":"cut","text":"Must not copy"}',
      );
      await Future<void>.delayed(Duration.zero);
      expect(clipboard, 'Một ký tự ế');
      expect(
        scripts.last,
        'window.wordEditor.completeSelectionClipboard(3,"",false)',
      );
    },
  );
  test(
    'thumbnail images retain page identity and reject obsolete generations',
    () {
      final controller = OfflineWordController();
      addTearDown(controller.dispose);
      controller.receive(
        '{"type":"pageThumbnailsReset","generation":4,"pageCount":8}',
      );
      controller.receive(
        jsonEncode({
          'type': 'pageThumbnail',
          'generation': 4,
          'page': 6,
          'content': base64Encode([1, 2, 3]),
        }),
      );
      expect(controller.pagePreviewImages.keys, [6]);
      expect(controller.pagePreviewImages[6], [1, 2, 3]);
      controller.receive(
        '{"type":"pageThumbnailsReset","generation":5,"pageCount":8}',
      );
      controller.receive(
        jsonEncode({
          'type': 'pageThumbnail',
          'generation': 4,
          'page': 1,
          'content': base64Encode([9]),
        }),
      );
      expect(controller.pagePreviewImages, isEmpty);
      expect(controller.error, isNull);
      expect(controller.isDirty, isFalse);
    },
  );
  test(
    'resize notification preserves ready document but genuine errors propagate',
    () {
      final controller = OfflineWordController();
      addTearDown(controller.dispose);
      controller.receive('{"type":"ready"}');
      controller.receive(
        jsonEncode({
          'type': 'error',
          'message':
              'ResizeObserver loop completed with undelivered notifications.',
        }),
      );
      expect(controller.ready, isTrue);
      expect(controller.error, isNull);
      expect(controller.isDirty, isFalse);
      controller.receive('{"type":"error","message":"Invalid document"}');
      expect(controller.error, 'Invalid document');
    },
  );

  test('virtualized previews retain their actual page numbers', () {
    final controller = OfflineWordController();
    addTearDown(controller.dispose);
    controller.receive(
      jsonEncode({
        'type': 'pagePreviews',
        'pageCount': 8,
        'pages': [
          {'page': 6, 'text': 'Actual sixth page'},
        ],
      }),
    );
    expect(controller.pagePreviewTexts.length, 8);
    expect(controller.pagePreviewTexts[0], isEmpty);
    expect(controller.pagePreviewTexts[5], 'Actual sixth page');
    controller.receive(
      jsonEncode({
        'type': 'pagePreviews',
        'pageCount': 8,
        'pages': [
          {'page': 7, 'text': 'Actual seventh page'},
        ],
      }),
    );
    expect(controller.pagePreviewTexts[5], 'Actual sixth page');
    expect(controller.pagePreviewTexts[6], 'Actual seventh page');
  });

  test('viewport page messages notify rail without changing document', () {
    final controller = OfflineWordController();
    addTearDown(controller.dispose);
    var updates = 0;
    controller.addListener(() => updates++);
    controller.receive(
      '{"type":"pageInfo","id":0,"currentPage":6,"pageCount":8}',
    );
    expect(controller.currentPage, 6);
    expect(updates, 1);
    controller.receive('{"type":"drawingLayout","pageCount":8,"anchors":[]}');
    expect(controller.currentPage, 6);
    expect(controller.isDirty, isFalse);
  });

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

  test(
    'pageInfo and goToPage update currentPage/pageCount without marking document dirty',
    () async {
      final controller = OfflineWordController();
      addTearDown(controller.dispose);
      controller.receive('{"type":"ready"}');
      controller.attach((script) async {
        if (script.contains('window.wordEditor.pageInfo(')) {
          final id = int.parse(
            RegExp(r'pageInfo\((\d+)\)').firstMatch(script)!.group(1)!,
          );
          controller.receive(
            jsonEncode({
              'type': 'pageInfo',
              'id': id,
              'currentPage': 2,
              'pageCount': 17,
            }),
          );
        } else if (script.contains('window.wordEditor.goToPage(')) {
          final match = RegExp(r'goToPage\((\d+),(\d+)\)').firstMatch(script)!;
          final id = int.parse(match.group(1)!);
          final target = int.parse(match.group(2)!);
          controller.receive(
            jsonEncode({
              'type': 'pageNavResult',
              'id': id,
              'success': target >= 1 && target <= 17,
              'currentPage': target.clamp(1, 17),
              'pageCount': 17,
            }),
          );
        }
      });

      final info = await controller.getPageInfo();
      expect(info.currentPage, 2);
      expect(info.pageCount, 17);
      expect(controller.currentPage, 2);
      expect(controller.pageCount, 17);

      expect(await controller.goToPage(9), isTrue);
      expect(controller.currentPage, 9);
      expect(controller.pageCount, 17);
      expect(await controller.goToPage(0), isFalse);
      expect(controller.isDirty, isFalse);
    },
  );
}

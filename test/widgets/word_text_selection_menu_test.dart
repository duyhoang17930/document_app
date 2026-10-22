import 'package:document_app/src/services/local_document_library.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'selection actions handle one character, paste, delete and clear only the selected formatting',
    (t) async {
      var clipboard = 'dán';
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = (call.arguments as Map)['text'] as String;
          }
          if (call.method == 'Clipboard.getData') return {'text': clipboard};
          if (call.method == 'Clipboard.hasStrings') {
            return {'value': clipboard.isNotEmpty};
          }
          return null;
        },
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final document = DocxDocument(
        OoxmlPackage.open(LocalDocumentFactory.docx(text: 'Tiếng Việt')),
      );
      document.selectText(0, 0, 10);
      document.toggleBold();
      var edits = 0;
      await t.pumpWidget(
        MaterialApp(
          locale: const Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: WordEditorSurface(
              document: document,
              onEdit: (_, _) => edits++,
            ),
          ),
        ),
      );
      final field = find.byType(TextField).first;
      await t.tap(field);
      await t.showKeyboard(field);
      final controller = t.widget<TextField>(field).controller!;
      final editable = t.state<EditableTextState>(
        find.byType(EditableText).first,
      );
      Future<void> select(int start, int end) async {
        controller.selection = TextSelection(
          baseOffset: start,
          extentOffset: end,
        );
        await t.pump();
        editable.showToolbar();
        await t.pumpAndSettle();
      }

      Future<void> action(String name) async {
        await t.tap(find.byKey(ValueKey('word-selection-$name')));
        await t.pumpAndSettle();
      }

      await select(2, 3);
      expect(find.text('Cắt'), findsOneWidget);
      expect(find.text('Sao chép'), findsOneWidget);
      expect(find.text('Dán'), findsOneWidget);
      expect(find.text('Xóa'), findsOneWidget);
      expect(find.text('Định dạng'), findsOneWidget);
      await action('copy');
      expect(clipboard, 'ế');
      expect(edits, 0);
      await select(2, 3);
      await action('format');
      await action('clear-format');
      expect(document.selectedText, 'ế');
      expect(document.isBold, isFalse);
      document.selectText(0, 0, 2);
      expect(document.isBold, isTrue);
      document.selectText(0, 3, 5);
      expect(document.isBold, isTrue);
      await select(2, 3);
      await action('cut');
      expect(controller.text, 'Ting Việt');
      expect(clipboard, 'ế');
      await select(2, 2);
      await action('paste');
      expect(controller.text, 'Tiếng Việt');
      await select(0, 5);
      await action('delete');
      expect(controller.text, ' Việt');
      expect(document.plainText, contains(' Việt'));
      expect(t.testTextInput.isVisible, isTrue);
      expect(t.takeException(), isNull);
    },
  );
}

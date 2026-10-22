import 'dart:io';
import 'dart:ui' as ui;
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/screens/word_document_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final capture = GlobalKey();
  setUpAll(() async {
    for (final entry in [('Regular', 400), ('Semibold', 600), ('Bold', 700)]) {
      await (FontLoader('SFProText')..addFont(
            rootBundle.load('assets/fonts/sf_pro/SF-Pro-Text-${entry.$1}.otf'),
          ))
          .load();
    }
  });

  Future<void> open(
    WidgetTester t,
    VoidCallback Function(BuildContext) action, {
    bool keyboard = true,
    double textScale = 1,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('vi'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.light().copyWith(
          textTheme: AppTheme.light().textTheme.apply(fontFamily: 'SFProText'),
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            viewInsets: EdgeInsets.only(bottom: keyboard ? 300 : 0),
            padding: const EdgeInsets.only(top: 24, bottom: 24),
            textScaler: TextScaler.linear(textScale),
          ),
          child: RepaintBoundary(key: capture, child: child!),
        ),
        home: Builder(
          builder: (context) => Scaffold(
            appBar: AppBar(title: const Text('Business - business letter')),
            body: Center(
              child: TextButton(
                onPressed: action(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
  }

  Future<void> screenshot(WidgetTester t, String name) async {
    expect(t.takeException(), isNull);
    await t.runAsync(() async {
      final boundary =
          capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = Directory('/tmp/word-document-dialogs');
      await dir.create(recursive: true);
      await File(
        '${dir.path}/$name.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  testWidgets('page prompt validates range and returns the selected page', (
    t,
  ) async {
    int? result;
    await open(
      t,
      (context) => () async {
        result = await WordGoToPageDialog.show(context, totalPages: 8);
      },
    );
    final input = find.byKey(const ValueKey('word-go-to-page-input'));
    final confirm = find.byKey(const ValueKey('word-go-to-page-confirm'));
    expect(find.text('Vui lòng nhập số trang (1-8)'), findsOneWidget);
    expect(t.widget<TextField>(input).keyboardType, TextInputType.number);
    expect(t.widget<FilledButton>(confirm).onPressed, isNull);
    await screenshot(t, 'dichuyendentrang');
    for (final invalid in ['0', '9']) {
      await t.enterText(input, invalid);
      await t.pump();
      expect(t.widget<FilledButton>(confirm).onPressed, isNull);
    }
    await t.enterText(input, '3');
    await t.pump();
    await t.tap(confirm);
    await t.pumpAndSettle();
    expect(result, 3);
  });

  testWidgets(
    'save-as shows base name, clears input, and returns trimmed new name',
    (t) async {
      String? result;
      await open(
        t,
        (context) => () async {
          result = await WordSaveAsDialog.show(
            context,
            documentName: 'Business - business letter.docx',
          );
        },
      );
      final input = find.byKey(const ValueKey('word-save-as-input'));
      final confirm = find.byKey(const ValueKey('word-save-as-confirm'));
      expect(
        t.widget<TextField>(input).controller!.text,
        'Business - business letter',
      );
      expect(find.text('Nhập tên tệp mới'), findsOneWidget);
      await screenshot(t, 'luuthanh');
      await t.tap(find.byKey(const ValueKey('word-save-as-clear')));
      await t.pump();
      expect(t.widget<TextField>(input).controller!.text, isEmpty);
      expect(t.widget<FilledButton>(confirm).onPressed, isNull);
      await t.enterText(input, '   New document   ');
      await t.pump();
      await t.tap(confirm);
      await t.pumpAndSettle();
      expect(result, 'New document');
    },
  );

  testWidgets('file info shows actual metadata and opens without keyboard', (
    t,
  ) async {
    final item = FileItem(
      id: 'letter',
      name: 'Business - business letter.docx',
      type: DocumentFileType.docx,
      location: const SandboxLocation('/tmp/letter.docx'),
      sizeBytes: 0,
      modifiedAt: DateTime(2026),
    );
    await open(
      t,
      (context) =>
          () =>
              WordFileInfoSheet.show(context, item: item, sizeBytes: 53 * 1024),
      keyboard: false,
    );
    for (final text in [
      'Thông tin tập tin',
      'Tên',
      'Kích thước',
      'Loại',
      'Vị trí',
      'Business - business letter',
      '53 KB',
      'docx',
      'Trong ứng dụng',
    ]) {
      expect(
        find.descendant(
          of: find.byType(WordFileInfoSheet),
          matching: find.text(text),
        ),
        findsOneWidget,
      );
    }
    expect(t.testTextInput.isVisible, isFalse);
    await screenshot(t, 'thongtintep');
  });

  testWidgets('prompts fit large text and allow cancelling without a result', (
    t,
  ) async {
    String? result = 'pending';
    await open(
      t,
      (context) => () async {
        result = await WordSaveAsDialog.show(
          context,
          documentName: 'A very long document title.docx',
        );
      },
      textScale: 2,
    );
    expect(t.takeException(), isNull);
    await t.tap(find.text('Hủy'));
    await t.pumpAndSettle();
    expect(result, isNull);
  });
}

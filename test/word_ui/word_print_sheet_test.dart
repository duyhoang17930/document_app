import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/screens/word_print_sheet.dart';
import 'package:document_app/src/services/word_print_service.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as pdf;

import 'word_print_settings_test.dart' show printFixture;

Future<void> ready(WidgetTester t, bool Function() check) async {
  for (var i = 0; i < 150 && !check(); i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await t.pump();
  }
  expect(check(), isTrue);
}

void main() {
  testWidgets(
    'print options follow the references and submit the chosen pages and copies',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.runAsync(() async {
        await (FontLoader('SFProText')..addFont(
              rootBundle.load('assets/fonts/sf_pro/SF-Pro-Text-Regular.otf'),
            ))
            .load();
      });
      final input = await printFixture(count: 3);
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..drawColor(Colors.white, BlendMode.src);
      canvas.drawRect(
        const Rect.fromLTWH(10, 10, 50, 10),
        Paint()..color = Colors.blue,
      );
      final picture = recorder.endRecording();
      final png = (await t.runAsync(() async {
        final bitmap = await picture.toImage(100, 140);
        final data = (await bitmap.toByteData(
          format: ui.ImageByteFormat.png,
        ))!.buffer.asUint8List();
        bitmap.dispose();
        picture.dispose();
        return data;
      }))!;
      final discovery = Completer<WordPrinterList>();
      final capture = GlobalKey();
      Uint8List? printed;
      final service = WordPrintService(
        layout: (callback, _, format) async {
          printed = await callback(format);
          return false;
        },
      );
      await t.pumpWidget(
        MaterialApp(
          locale: const Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () {
                  showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => SizedBox(
                      height: 780,
                      child: RepaintBoundary(
                        key: capture,
                        child: WordPrintSheet(
                          pdf: input,
                          name: 'Test.docx',
                          service: service,
                          raster: (_, _) async => png,
                          discoverPrinters: () => discovery.future,
                        ),
                      ),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Open'));
      await t.pump();
      await ready(t, () => find.text('Bản sao').evaluate().isNotEmpty);
      await t.pumpAndSettle();
      expect(find.text('Trang 1/3'), findsOneWidget);
      expect(
        t
            .widget<IconButton>(find.byKey(const ValueKey('word-print-submit')))
            .onPressed,
        isNull,
      );
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump();
      await t.runAsync(() async {
        final image =
            await (capture.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await Directory('/tmp/word-ui-ux').create(recursive: true);
        await File(
          '/tmp/word-ui-ux/print-options-vi.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      await t.tap(find.byKey(const ValueKey('word-print-copies-plus')));
      await t.pump();
      await t.tap(find.byKey(const ValueKey('word-print-preview-select-0')));
      await t.pump();
      await t.tap(find.byKey(const ValueKey('word-print-paper')));
      await t.pumpAndSettle();
      await t.tap(find.text('US Letter'));
      await t.pump();
      await t.tap(find.byKey(const ValueKey('word-print-back')));
      await t.pump();
      expect(find.text('US Letter'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('word-print-range')));
      await t.pumpAndSettle();
      expect(find.byType(CupertinoPicker), findsNWidgets(2));
      t
          .widget<CupertinoPicker>(
            find.byKey(const ValueKey('word-print-range-first')),
          )
          .scrollController!
          .jumpToItem(1);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('word-print-back')));
      await t.pump();
      await t.tap(find.byKey(const ValueKey('word-print-range')));
      await t.pumpAndSettle();
      expect(
        t
            .widget<CupertinoPicker>(
              find.byKey(const ValueKey('word-print-range-first')),
            )
            .scrollController!
            .selectedItem,
        1,
      );
      await t.tap(find.byKey(const ValueKey('word-print-back')));
      await t.pump();
      await t.tap(find.byKey(const ValueKey('word-print-layout')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('word-print-pages-per-sheet')));
      await t.pumpAndSettle();
      expect(find.text('In dưới dạng sách nhỏ'), findsOneWidget);
      await t.tap(find.text('2').last);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('word-print-border')));
      await t.pumpAndSettle();
      await t.tap(find.text('Hai đường mảnh'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('word-print-flip')));
      await t.pump();
      await t.tap(find.byKey(const ValueKey('word-print-back')));
      await t.pump();
      await t.tap(find.byKey(const ValueKey('word-print-printer')));
      await t.pump();
      expect(find.text('Đang tìm kiếm máy in...'), findsOneWidget);
      discovery.complete(const WordPrinterList());
      await t.pumpAndSettle();
      expect(find.text('Không tìm thấy máy in.'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('word-print-system-printer')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('word-print-submit')));
      await t.pump();
      await ready(t, () => printed != null);
      await t.pumpAndSettle();
      final result = pdf.PdfDocument(inputBytes: printed!);
      expect(result.pages.count, 2); // 2 remaining pages / 2-up, twice.
      expect(result.pages[0].size.width, closeTo(612, 1));
      final text = pdf.PdfTextExtractor(result).extractText();
      expect(text, isNot(contains('Source page 1')));
      expect(text, contains('Source page 2'));
      expect(text, contains('Source page 3'));
      result.dispose();
      expect(t.takeException(), isNull);
    },
  );
}

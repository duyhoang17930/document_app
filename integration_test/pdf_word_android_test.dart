import 'dart:io';
import 'package:document_app/engines/docx/src/drawing/docx_drawing_codec.dart';
import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:document_app/engines/docx/src/web/offline_word_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:pdfrx/pdfrx.dart' show PdfDocument, pdfrxFlutterInitialize;
import 'package:image/image.dart' as img;
import 'package:webview_flutter/webview_flutter.dart';
import 'package:document_app/src/services/pdf_word/pdf_word_service.dart';
import 'package:document_app/engines/docx/src/docx_document.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/engines/docx/src/docx_file_store.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Android PDF text and Vietnamese OCR survive Word editor save and reopen',
    (tester) async {
      await tester.runAsync(() async {
        final dir = await (await getTemporaryDirectory()).createTemp(
          'pdf-word-acceptance-',
        );
        try {
          await pdfrxFlutterInitialize();
          final font = pw.Font.ttf(
            await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
          );
          final source = pw.Document();
          source.addPage(
            pw.Page(
              pageFormat: const PdfPageFormat(600, 300, marginAll: 30),
              build: (_) => pw.Text(
                'Tiếng Việt Đặng Thị Ánh\nOffline English OCR test 2026',
                style: pw.TextStyle(font: font, fontSize: 24),
              ),
            ),
          );
          final text = File('${dir.path}/text.pdf');
          final original = await source.save();
          await text.writeAsBytes(original);
          final result = await const PdfWordService().convert(text.path);
          expect(result.pages, [PdfWordPageKind.text]);
          final package = validatedDocxPackage(result.bytes);
          expect(
            DocxDocument(package).plainText,
            contains('Tiếng Việt Đặng Thị Ánh'),
          );
          final native = await PdfDocument.openFile(text.path);
          final raster = await native.pages.single.render(
            fullWidth: 1800,
            fullHeight: 900,
          );
          expect(raster, isNotNull);
          final image = img.Image.fromBytes(
            width: raster!.width,
            height: raster.height,
            bytes: raster.pixels.buffer,
            numChannels: 4,
            order: img.ChannelOrder.bgra,
          );
          final png = img.encodePng(image);
          raster.dispose();
          await native.dispose();
          final scan = pw.Document();
          scan.addPage(
            pw.Page(
              pageFormat: const PdfPageFormat(600, 300, marginAll: 0),
              build: (_) => pw.Image(pw.MemoryImage(png)),
            ),
          );
          final scanned = File('${dir.path}/scan.pdf');
          final scanBytes = await scan.save();
          await scanned.writeAsBytes(scanBytes);
          final recognized = await const PdfWordService().convert(scanned.path);
          expect(recognized.pages, [PdfWordPageKind.scan]);
          final plain = DocxDocument(
            validatedDocxPackage(recognized.bytes),
          ).plainText;
          expect(plain, contains('Tiếng Việt'));
          expect(plain, contains('Offline English OCR test 2026'));
          expect(recognized.warnings, contains('ocr-check-text'));
          final saved = File('${dir.path}/converted.docx');
          await const DocxFileStore().write(saved.uri, recognized.bytes);
          expect(
            DocxDocument(
              validatedDocxPackage(await const DocxFileStore().read(saved.uri)),
            ).plainText,
            plain,
          );
          expect(await text.readAsBytes(), original);
          expect(await scanned.readAsBytes(), scanBytes);

          var editorBytes = prepareDrawingDocument(recognized.bytes).bytes;
          final store = const DocxFileStore();
          await store.write(saved.uri, editorBytes);
          final controller = OfflineWordController(sourceBytes: editorBytes);
          try {
            await tester.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: OfflineWordSurface(
                    key: UniqueKey(),
                    bytes: editorBytes,
                    controller: controller,
                  ),
                ),
              ),
            );
            final deadline = DateTime.now().add(const Duration(seconds: 100));
            while (!controller.ready &&
                controller.error == null &&
                DateTime.now().isBefore(deadline)) {
              await tester.pump(const Duration(milliseconds: 100));
            }
            expect(controller.error, isNull);
            expect(controller.ready, isTrue);

            final web = tester
                .widget<WebViewWidget>(find.byType(WebViewWidget))
                .platform
                .params
                .controller;
            final inserted = await web.runJavaScriptReturningResult('''(() => {
              const main = window.wordEditor.editor.activeEditor;
              const active = main.presentationEditor?.getActiveEditor?.() ?? main;
              const phrase = 'Offline English OCR test 2026';
              let position = -1;
              active.state.doc.descendants((node, pos) => {
                if (position < 0 && node.isText && node.text.includes(phrase)) {
                  position = pos + node.text.indexOf(phrase) + phrase.length;
                }
              });
              if (position < 0) throw new Error('Converted OCR text missing in editor');
              active.commands.setTextSelection({from: position, to: position});
              window.wordEditor.insertText(' PDFWORD-ANDROID-EDIT');
              return position;
            })()''');
            expect(inserted, greaterThan(0));
            await tester.pump(const Duration(milliseconds: 100));

            final firstSave = await controller.exportDocument();
            await store.write(saved.uri, firstSave.bytes);
            editorBytes = await store.read(saved.uri);
            var savedText = DocxDocument(
              validatedDocxPackage(editorBytes),
            ).plainText;
            expect(savedText, contains('Tiếng Việt Đặng Thị Ánh'));
            expect(savedText, contains('PDFWORD-ANDROID-EDIT'));
          } finally {
            await tester.pumpWidget(const SizedBox.shrink());
            controller.dispose();
            await tester.pump(const Duration(milliseconds: 100));
          }

          final reopenedController = OfflineWordController(
            sourceBytes: editorBytes,
          );
          try {
            await tester.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: OfflineWordSurface(
                    key: UniqueKey(),
                    bytes: editorBytes,
                    controller: reopenedController,
                  ),
                ),
              ),
            );
            final reopenDeadline = DateTime.now().add(
              const Duration(seconds: 100),
            );
            while (!reopenedController.ready &&
                reopenedController.error == null &&
                DateTime.now().isBefore(reopenDeadline)) {
              await tester.pump(const Duration(milliseconds: 100));
            }
            expect(reopenedController.error, isNull);
            expect(reopenedController.ready, isTrue);
            final secondSave = await reopenedController.exportDocument();
            await store.write(saved.uri, secondSave.bytes);
            final reopenedText = DocxDocument(
              validatedDocxPackage(await store.read(saved.uri)),
            ).plainText;
            expect(reopenedText, contains('Tiếng Việt Đặng Thị Ánh'));
            expect(reopenedText, contains('PDFWORD-ANDROID-EDIT'));
          } finally {
            await tester.pumpWidget(const SizedBox.shrink());
            reopenedController.dispose();
            await tester.pump(const Duration(milliseconds: 100));
          }
        } finally {
          await dir.delete(recursive: true);
        }
      });
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

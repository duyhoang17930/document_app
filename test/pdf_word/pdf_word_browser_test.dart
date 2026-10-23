import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart' show Pdfrx;
import 'package:document_app/src/services/pdf_word/pdf_word_service.dart';
import 'package:document_app/engines/docx/src/drawing/docx_drawing_codec.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/engines/docx/src/docx_document.dart';
import 'package:document_app/engines/docx/src/docx_file_store.dart';
import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:document_app/engines/docx/src/web/offline_word_server.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'generated PDF→DOCX opens, edits, preserves, saves and reopens twice in real editor',
    () async {
      final root = await Directory.systemTemp.createTemp('pdf-word-browser-');
      addTearDown(() => root.delete(recursive: true));
      Pdfrx.getCacheDirectory = () => root.path;
      Pdfrx.pdfiumModulePath = File(
        'build/native_assets/linux/libpdfium.so',
      ).absolute.path;
      final font = pw.Font.ttf(
        await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
      );
      final pdf = pw.Document();
      for (final text in ['Đầu Việt editable PDF', 'Trang hai Hello Word']) {
        pdf.addPage(
          pw.Page(
            build: (_) => pw.Text(text, style: pw.TextStyle(font: font)),
          ),
        );
      }
      final input = File('${root.path}/source.pdf');
      await input.writeAsBytes(await pdf.save());
      final original = await input.readAsBytes();
      final converted = await PdfWordService(
        initialize: () async {},
      ).convert(input.path);
      var bytes = prepareDrawingDocument(converted.bytes).bytes;
      for (final pass in [1, 2]) {
        final controller = OfflineWordController(sourceBytes: bytes);
        final server = OfflineWordServer(
          bytes,
          exports: controller.exportInbox,
        );
        await server.start();
        controller.receive('{"type":"ready"}');
        controller.attach((script) async {
          final run = await Process.run('node', [
            'tools/word_editor/tests/pdf-word-client.mjs',
            server.uri.toString(),
            script,
            '$pass',
          ]);
          if (run.exitCode != 0) {
            throw StateError('browser fixture: ${run.stderr}');
          }
          final messages =
              (jsonDecode(run.stdout.toString()) as Map)['messages'] as List;
          for (final message in messages) {
            controller.receive(jsonEncode(message));
          }
        }, exportBase: server.uri);
        try {
          final exported = await controller.exportDocument();
          final target = File('${root.path}/saved.docx');
          await const DocxFileStore().write(target.uri, exported.bytes);
          bytes = await const DocxFileStore().read(target.uri);
          final text = DocxDocument(validatedDocxPackage(bytes)).plainText;
          expect(text, contains('Đầu Việt editable PDF'));
          expect(text, contains('Trang hai Hello Word'));
          for (var i = 1; i <= pass; i++) {
            expect(text, contains('PDFWORD-EDIT-$i'));
          }
        } finally {
          controller.dispose();
          await server.close();
        }
      }
      expect(await input.readAsBytes(), original);
    },
    skip: !const bool.fromEnvironment('RUN_PDF_WORD_BROWSER'),
    timeout: const Timeout(Duration(minutes: 4)),
  );
}

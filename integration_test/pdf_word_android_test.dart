import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:pdfrx/pdfrx.dart' show PdfDocument, pdfrxFlutterInitialize;
import 'package:image/image.dart' as img;
import 'package:document_app/src/services/pdf_word/pdf_word_service.dart';
import 'package:document_app/engines/docx/src/docx_document.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/engines/docx/src/docx_file_store.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Android offline PDF text and real eng+vie OCR create editable Word',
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
          expect(
            DocxDocument(validatedDocxPackage(result.bytes)).plainText,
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
        } finally {
          await dir.delete(recursive: true);
        }
      });
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

import 'package:document_app/src/services/word_print_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import '../word_pdf/word_pdf_storage_test.dart' show testPdf;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'fixed print snapshot survives repeat callbacks and differing paper settings',
    () async {
      final input = await testPdf('Tiếng Việt – bản in hiện tại');
      final original = Uint8List.fromList(input);
      var calls = 0;
      final service = WordPrintService(
        layout: (callback, name, format) async {
          calls++;
          expect(name, 'Report.docx');
          expect(format.width, closeTo(PdfPageFormat.a4.width, 1));
          final first = await callback(PdfPageFormat.a4);
          input.fillRange(0, input.length, 0);
          first[0] =
              0; // Native callers cannot mutate the next callback's cache.
          final second = await callback(PdfPageFormat.letter.landscape);
          expect(second, original);
          return false;
        },
      );
      expect(await service.print(input, 'Report.docx'), isFalse);
      expect(calls, 1);
    },
  );
  test(
    'invalid PDF never reaches the OS; native failure remains a failure',
    () async {
      var calls = 0;
      final service = WordPrintService(
        layout: (_, _, _) async {
          calls++;
          throw PlatformException(code: 'printUnavailable');
        },
      );
      await expectLater(
        service.print(Uint8List.fromList([1, 2]), 'Report'),
        throwsA(anything),
      );
      expect(calls, 0);
      await expectLater(
        service.print(await testPdf('test'), 'Report'),
        throwsA(isA<PlatformException>()),
      );
      expect(calls, 1);
    },
  );
}

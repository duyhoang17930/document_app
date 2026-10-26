import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'word_pdf/word_pdf_codec.dart';

typedef WordPrintLayout =
    Future<bool> Function(
      LayoutCallback callback,
      String name,
      PdfPageFormat format,
    );

Future<bool> _systemPrint(
  LayoutCallback callback,
  String name,
  PdfPageFormat format,
) => Printing.layoutPdf(
  onLayout: callback,
  name: name,
  format: format,
  dynamicLayout: false,
);

/// Prints an immutable, already laid out PDF without re-exporting the live editor.
class WordPrintService {
  const WordPrintService({this.layout = _systemPrint});
  final WordPrintLayout layout;

  Future<bool> print(
    Uint8List pdf,
    String name, {
    Printer? printer,
    String? correlationId,
  }) async {
    final id = correlationId ?? '${DateTime.now().microsecondsSinceEpoch}';
    final totalWatch = Stopwatch()..start();
    final snapshot = Uint8List.fromList(pdf);
    final validationWatch = Stopwatch()..start();
    final pages = await compute(inspectWordPdfPages, snapshot);
    debugPrint(
      '[WordPrintPerf] id=$id phase=pdf_inspect ms=${validationWatch.elapsedMilliseconds} bytes=${snapshot.lengthInBytes} pages=${pages.length}',
    );
    final (width, height) = pages.first;
    final format = PdfPageFormat(width, height, marginAll: 0);
    if (printer != null) {
      debugPrint('[WordPrintPerf] id=$id phase=native_direct_print_invocation');
      final completed = await Printing.directPrintPdf(
        printer: printer,
        onLayout: (_) async => Uint8List.fromList(snapshot),
        name: name,
        format: format,
        dynamicLayout: false,
      );
      debugPrint(
        '[WordPrintPerf] id=$id phase=native_direct_print_return ms=${totalWatch.elapsedMilliseconds} completed=$completed',
      );
      return completed;
    }
    debugPrint('[WordPrintPerf] id=$id phase=native_print_invocation');
    final completed = await layout(
      (_) async {
        debugPrint(
          '[WordPrintPerf] id=$id phase=android_requested_pdf elapsedMs=${totalWatch.elapsedMilliseconds}',
        );
        return Uint8List.fromList(snapshot);
      },
      name,
      format,
    );
    debugPrint(
      '[WordPrintPerf] id=$id phase=native_print_return ms=${totalWatch.elapsedMilliseconds} completed=$completed',
    );
    return completed;
  }
}

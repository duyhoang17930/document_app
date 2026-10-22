import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf_document/pdf_document.dart' as reader;
import 'package:printing/printing.dart';
import 'word_pdf/word_pdf_codec.dart';

typedef WordPrintLayout =
    Future<bool> Function(
      LayoutCallback callback,
      String name,
      PdfPageFormat format,
    );

(double, double) _printSize(Uint8List bytes) {
  validateWordPdf(bytes);
  final page = reader.PdfDocument.open(bytes).page(0).mediaBox;
  return (page.width, page.height);
}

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

  Future<bool> print(Uint8List pdf, String name, {Printer? printer}) async {
    final snapshot = Uint8List.fromList(pdf);
    final (width, height) = await compute(_printSize, snapshot);
    final format = PdfPageFormat(width, height, marginAll: 0);
    if (printer != null) {
      return Printing.directPrintPdf(
        printer: printer,
        onLayout: (_) async => Uint8List.fromList(snapshot),
        name: name,
        format: format,
        dynamicLayout: false,
      );
    }
    return layout((_) async => Uint8List.fromList(snapshot), name, format);
  }
}

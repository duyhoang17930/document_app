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

/// The renderer produces fixed PDF pages; request their original paper size.
/// The native system controls placement; this does not reflow DOCX. Ranges/copies are
/// applied once by the OS. A callback never re-exports the live editor.
class WordPrintService {
  const WordPrintService({this.layout = _systemPrint});
  final WordPrintLayout layout;

  Future<bool> print(Uint8List pdf, String name) async {
    final snapshot = Uint8List.fromList(pdf);
    final (width, height) = await compute(_printSize, snapshot);
    return layout(
      (_) async => Uint8List.fromList(snapshot),
      name,
      PdfPageFormat(width, height, marginAll: 0),
    );
  }
}

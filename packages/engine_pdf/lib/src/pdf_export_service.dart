import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

abstract interface class PdfExportService {
  Future<Uint8List> createBlankDocument({required String title});

  Future<void> printDocument(Uint8List bytes);
}

final class DefaultPdfExportService implements PdfExportService {
  const DefaultPdfExportService();

  @override
  Future<Uint8List> createBlankDocument({required String title}) async {
    final document = pw.Document();
    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (context) =>
            pw.Center(child: pw.Text(title, style: pw.TextStyle(fontSize: 22))),
      ),
    );
    return document.save();
  }

  @override
  Future<void> printDocument(Uint8List bytes) async {
    await Printing.layoutPdf(onLayout: (_) async => bytes);
  }
}

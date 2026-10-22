import 'dart:typed_data';

import 'package:printing/printing.dart';

/// Opens the platform print controller for a PDF.
///
/// On iOS this presents the native print options screen, including printer,
/// copies, page range, paper size, layout, and the page preview.
Future<bool> printPdfBytes(Uint8List bytes, {String name = 'Document'}) =>
    Printing.layoutPdf(
      name: name,
      dynamicLayout: true,
      usePrinterSettings: false,
      onLayout: (_) async => bytes,
    );

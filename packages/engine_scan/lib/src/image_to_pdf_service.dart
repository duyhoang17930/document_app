import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

abstract interface class ImageToPdfService {
  Future<Uint8List> convert(List<Uint8List> images);
}

final class DefaultImageToPdfService implements ImageToPdfService {
  const DefaultImageToPdfService();

  @override
  Future<Uint8List> convert(List<Uint8List> images) async {
    final document = pw.Document();
    for (final image in images) {
      document.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (context) => pw.Center(child: pw.Image(pw.MemoryImage(image))),
        ),
      );
    }
    return document.save();
  }
}

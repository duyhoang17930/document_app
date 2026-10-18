import 'dart:io';
import 'package:document_app/src/services/word_pdf/word_pdf_codec.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as pdf;

void main() {
  test(
    'native page assembler retains real browser PDF resources and Vietnamese text',
    () async {
      const input = String.fromEnvironment('WORD_PDF_PAGES');
      const output = String.fromEnvironment('WORD_PDF_OUTPUT');
      final bytes = assembleWordPdfPages([
        for (var i = 1; i <= 3; i++)
          await File('$input/page-$i.pdf').readAsBytes(),
      ]);
      expect(validateWordPdf(bytes), 3);
      final doc = pdf.PdfDocument(inputBytes: bytes);
      final text = pdf.PdfTextExtractor(doc).extractText();
      expect(text, contains('Product'));
      expect(text, contains('Second page'));
      expect(text, contains('Tiếng Việt'));
      doc.dispose();
      await File(output).writeAsBytes(bytes);
    },
  );
}

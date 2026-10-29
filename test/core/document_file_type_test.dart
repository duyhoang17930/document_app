import 'package:document_app/core/document_app_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('detects supported document types from file names', () {
    expect(DocumentFileType.fromFileName('report.DOCX'), DocumentFileType.docx);
    expect(DocumentFileType.fromFileName('sheet.xlsx'), DocumentFileType.xlsx);
    expect(DocumentFileType.fromFileName('slides.pptx'), DocumentFileType.pptx);
    expect(DocumentFileType.fromFileName('scan.pdf'), DocumentFileType.pdf);
    expect(DocumentFileType.fromFileName('photo.jpeg'), DocumentFileType.image);
    expect(DocumentFileType.fromFileName('archive.zip'), DocumentFileType.zip);
    expect(DocumentFileType.fromFileName('ARCHIVE.ZIP'), DocumentFileType.zip);
  });
}

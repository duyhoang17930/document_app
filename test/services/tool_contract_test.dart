import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/services/tool_contract.dart';
import 'package:flutter_test/flutter_test.dart';

FileItem file(DocumentFileType type) => FileItem(
  id: type.name,
  name: 'test.${type.extension}',
  type: type,
  location: const MissingLocation('test'),
  sizeBytes: 0,
  modifiedAt: DateTime(2026),
);
void main() {
  test(
    'merge requires two compatible PDFs; single-file tools reject multiple inputs',
    () {
      final pdf = file(DocumentFileType.pdf);
      final doc = file(DocumentFileType.docx);
      expect(ToolContract.forAction('merge').acceptsSelection([pdf]), isFalse);
      expect(
        ToolContract.forAction('merge').acceptsSelection([pdf, pdf]),
        isTrue,
      );
      expect(
        ToolContract.forAction('merge').acceptsSelection([pdf, doc]),
        isFalse,
      );
      expect(
        ToolContract.forAction('wordToPdf').acceptsSelection([doc]),
        isTrue,
      );
      expect(
        ToolContract.forAction('wordToPdf').acceptsSelection([doc, doc]),
        isFalse,
      );
      expect(
        ToolContract.forAction('unknown').acceptsSelection([pdf]),
        isFalse,
      );
    },
  );
}

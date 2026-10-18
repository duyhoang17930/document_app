import 'package:document_app/core/document_app_core.dart';
import 'tool_file_picker.dart';

/// Single source for picker compatibility and execution cardinality.
class ToolContract {
  const ToolContract(
    this.action,
    this.types, {
    this.minimum = 1,
    this.multiple = false,
    this.output = DocumentFileType.pdf,
  });
  final String action;
  final Set<DocumentFileType> types;
  final int minimum;
  final bool multiple;
  final DocumentFileType? output;
  bool accepts(FileItem file) => types.contains(file.type);
  bool acceptsSelection(List<FileItem> files) =>
      files.length >= minimum &&
      (multiple || files.length == 1) &&
      files.every(accepts);
  ToolFilePickerSpec get picker => ToolFilePickerSpec(
    types: types,
    allowMultiple: multiple,
    allowUnknown: types.contains(DocumentFileType.unknown),
  );

  static ToolContract forAction(String action) => switch (action) {
    'wordToPdf' => ToolContract(action, const {DocumentFileType.docx}),
    'excelToPdf' => ToolContract(action, const {DocumentFileType.xlsx}),
    'pptToPdf' => ToolContract(action, const {DocumentFileType.pptx}),
    'imageToPdf' => ToolContract(action, const {
      DocumentFileType.image,
    }, multiple: true),
    'merge' => ToolContract(
      action,
      const {DocumentFileType.pdf},
      minimum: 2,
      multiple: true,
    ),
    'pdfToWord' => ToolContract(action, const {
      DocumentFileType.pdf,
    }, output: DocumentFileType.docx),
    'pdfToImage' => ToolContract(action, const {
      DocumentFileType.pdf,
    }, output: DocumentFileType.image),
    'split' ||
    'lock' ||
    'unlock' ||
    'annotate' ||
    'sign' => ToolContract(action, const {DocumentFileType.pdf}),
    'ocr' => ToolContract(action, const {
      DocumentFileType.pdf,
      DocumentFileType.image,
    }, output: null),
    'share' => ToolContract(
      action,
      DocumentFileType.values.toSet(),
      output: null,
    ),
    'print' => ToolContract(action, const {
      DocumentFileType.docx,
      DocumentFileType.xlsx,
      DocumentFileType.pptx,
      DocumentFileType.pdf,
      DocumentFileType.image,
    }),
    'compress' => ToolContract(
      action,
      DocumentFileType.values.toSet(),
      multiple: true,
      output: DocumentFileType.unknown,
    ),
    _ => ToolContract(action, const {}, output: null),
  };
}

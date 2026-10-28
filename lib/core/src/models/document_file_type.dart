enum DocumentFileType {
  docx,
  xlsx,
  pptx,
  pdf,
  image,
  zip,
  unknown;

  static DocumentFileType fromFileName(String fileName) {
    final extension = fileName.split('.').last.toLowerCase();
    return switch (extension) {
      'docx' => DocumentFileType.docx,
      'xlsx' => DocumentFileType.xlsx,
      'pptx' => DocumentFileType.pptx,
      'pdf' => DocumentFileType.pdf,
      'zip' => DocumentFileType.zip,
      'jpg' || 'jpeg' || 'png' || 'webp' || 'heic' => DocumentFileType.image,
      _ => DocumentFileType.unknown,
    };
  }

  String get extension => switch (this) {
    DocumentFileType.docx => 'docx',
    DocumentFileType.xlsx => 'xlsx',
    DocumentFileType.pptx => 'pptx',
    DocumentFileType.pdf => 'pdf',
    DocumentFileType.image => 'jpg',
    DocumentFileType.zip => 'zip',
    DocumentFileType.unknown => 'bin',
  };
}

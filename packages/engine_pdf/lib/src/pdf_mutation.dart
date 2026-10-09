enum PdfMutationCapability {
  textAnnotation,
  inkAnnotation,
  highlightAnnotation,
  merge,
  split,
  passwordLock,
  passwordUnlock,
  redaction,
}

abstract interface class PdfMutationAdapter {
  Set<PdfMutationCapability> get supportedCapabilities;
}

class UnsupportedPdfMutation implements Exception {
  const UnsupportedPdfMutation(this.operation);

  final String operation;

  @override
  String toString() => 'PDF operation is not supported yet: $operation';
}

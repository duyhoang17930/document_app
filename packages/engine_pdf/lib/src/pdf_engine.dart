import 'package:flutter/widgets.dart';
import 'package:pdfrx/pdfrx.dart';

import 'package:document_app_core/document_app_core.dart';

class PdfSource {
  const PdfSource(this.path);

  final String path;
}

final class PdfEngine implements DocumentEngine<PdfSource> {
  const PdfEngine();

  @override
  DocumentFileType get fileType => DocumentFileType.pdf;

  @override
  Future<PdfSource> open(Uri source, {String? password}) async {
    if (source.scheme != 'file') {
      throw const UnsupportedFileFailure('non-file PDF source');
    }
    return PdfSource(source.toFilePath());
  }

  @override
  Widget buildViewer(PdfSource model) => PdfViewer.file(model.path);

  @override
  void perform(EditCommand command, PdfSource model) {
    throw const UnsupportedFileFailure('PDF mutation is not enabled');
  }

  @override
  Future<void> save(PdfSource model, Uri target) {
    throw const UnsupportedFileFailure(
      'PDF save requires a validated mutation adapter',
    );
  }

  @override
  Future<Uri> export(PdfSource model, String format) {
    throw const UnsupportedFileFailure('PDF export format is not enabled');
  }
}

import 'dart:typed_data';

import 'package:pdf_document/pdf_document.dart' as pdf;
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';

void validateWordPdfInput(Uint8List bytes) {
  validateWordPdfInputPackage(bytes);
}

OoxmlPackage validateWordPdfInputPackage(Uint8List bytes) {
  final package = validatedDocxPackage(bytes);
  if (package.partNames.any(
    (p) => p.toLowerCase().endsWith('vbaproject.bin'),
  )) {
    throw const FormatException('pdfActiveContentUnsupported');
  }
  for (final name in package.partNames.where((p) => p.endsWith('.rels'))) {
    for (final rel in package.readXml(name).rootElement.childElements) {
      if (rel.getAttribute('TargetMode') == 'External' &&
          !(rel.getAttribute('Type') ?? '').endsWith('/hyperlink')) {
        throw const FormatException('pdfExternalResourceUnsupported');
      }
    }
  }
  return package;
}

List<(double, double)> inspectWordPdfPages(Uint8List bytes) {
  final document = pdf.PdfDocument.open(bytes);
  if (document.pageCount < 1) throw const FormatException('pdfEmptyOutput');
  return [
    for (var i = 0; i < document.pageCount; i++)
      _validatedMediaBox(
        document.page(i).mediaBox.width,
        document.page(i).mediaBox.height,
      ),
  ];
}

(double, double) _validatedMediaBox(double width, double height) {
  if (!width.isFinite || !height.isFinite || width <= 0 || height <= 0) {
    throw const FormatException('pdfInvalidPageSize');
  }
  return (width, height);
}

int validateWordPdf(Uint8List bytes) => inspectWordPdfPages(bytes).length;

Uint8List assembleWordPdfPages(List<Uint8List> pages) {
  return assembleWordPdfPagesWithMetrics(pages)['bytes']! as Uint8List;
}

Map<String, Object> assembleWordPdfPagesWithMetrics(List<Uint8List> pages) {
  if (pages.isEmpty) throw const FormatException('pdfEmptyOutput');
  final pageValidationWatch = Stopwatch()..start();
  for (final page in pages) {
    if (validateWordPdf(page) != 1) {
      throw const FormatException('pdfUnexpectedPagination');
    }
  }
  final pageValidationMs = pageValidationWatch.elapsedMilliseconds;
  final mergeWatch = Stopwatch()..start();
  final first = pdf.PdfDocument.open(pages.first);
  final editor = pdf.PdfEditor(first);
  for (final bytes in pages.skip(1)) {
    editor.appendPagesFrom(pdf.PdfDocument.open(bytes));
  }
  final output = editor.save();
  final mergeMs = mergeWatch.elapsedMilliseconds;
  final outputValidationWatch = Stopwatch()..start();
  if (validateWordPdf(output) != pages.length) {
    throw const FormatException('pdfMissingPages');
  }
  return {
    'bytes': output,
    'pageValidationMs': pageValidationMs,
    'mergeMs': mergeMs,
    'outputValidationMs': outputValidationWatch.elapsedMilliseconds,
  };
}

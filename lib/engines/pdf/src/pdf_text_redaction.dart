import 'dart:math' as math;
import 'package:pdfrx/pdfrx.dart' as viewer;
import 'package:pdf_document/pdf_document.dart';

/// Preserve separate text fragments instead of covering the envelope between
/// lines. PDFium text coordinates are relative to the visible page box.
Map<int, List<PdfRect>> pdfTextRedactionRegions(
  Iterable<viewer.PdfPageTextRange> ranges,
  PdfRect Function(int pageIndex) pageBounds,
) {
  final result = <int, List<PdfRect>>{};
  for (final range in ranges) {
    if (range.start >= range.end) continue;
    final pageIndex = range.pageNumber - 1;
    final box = pageBounds(pageIndex);
    for (final fragment in range.enumerateFragmentBoundingRects()) {
      final bounds = fragment.bounds;
      final rect = PdfRect(
        math.max(box.left, box.left + bounds.left),
        math.max(box.bottom, box.bottom + bounds.bottom),
        math.min(box.right, box.left + bounds.right),
        math.min(box.top, box.bottom + bounds.top),
      );
      if (rect.width > 0 && rect.height > 0) {
        result.putIfAbsent(pageIndex, () => []).add(rect);
      }
    }
  }
  return result;
}

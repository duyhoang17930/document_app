import 'dart:io';
import 'dart:math' as math;
import 'package:pdf_document/pdf_document.dart' as parser;
import 'package:pdf_cos/pdf_cos.dart';
import 'pdf_word_model.dart';

class PdfWordPageInfo {
  const PdfWordPageInfo(
    this.width,
    this.height,
    this.rotation,
    this.rules,
    this.pictures,
    this.hasUnmappedGraphics,
  );
  final double width, height;
  final int rotation;
  final List<WordBox> rules, pictures;
  final bool hasUnmappedGraphics;
  double get displayedWidth => rotation % 180 == 0 ? width : height;
  double get displayedHeight => rotation % 180 == 0 ? height : width;
}

/// Called in a worker. Only serializable geometry returns; no native handles.
List<PdfWordPageInfo> analyzePdfWordSource(String path, String password) {
  try {
    final file = File(path);
    if (file.lengthSync() > 100 * 1024 * 1024) {
      throw const PdfWordFailure('source-too-large');
    }
    final doc = parser.PdfDocument.open(
      file.readAsBytesSync(),
      password: password,
    );
    if (doc.pageCount < 1 || doc.pageCount > 100) {
      throw const PdfWordFailure('page-limit-100');
    }
    final result = <PdfWordPageInfo>[];
    for (var i = 0; i < doc.pageCount; i++) {
      final page = doc.page(i), crop = doc.page(i).cropBox;
      final rules = <WordBox>[], pictures = <WordBox>[];
      var unmapped = false;
      final elements = parser.PdfPageElements.of(doc, i).elements;
      if (elements.length > 200000) {
        throw PdfWordFailure('page-too-complex', page: i + 1);
      }
      for (final element in elements) {
        final box = element.bounds;
        if (element.kind == parser.PdfElementKind.form ||
            element.kind == parser.PdfElementKind.shading) {
          unmapped = true;
          continue;
        }
        if (box == null) continue;
        final transformed = rotatePdfWordBox(
          WordBox(
            box.left - crop.left,
            crop.height - (box.top - crop.bottom),
            box.width,
            box.height,
          ),
          crop.width,
          crop.height,
          page.rotation,
        );
        if (element.kind == parser.PdfElementKind.image ||
            element.kind == parser.PdfElementKind.inlineImage) {
          pictures.add(transformed);
        }
        if (element.kind == parser.PdfElementKind.path) {
          if (transformed.width <= 2 || transformed.height <= 2) {
            rules.add(transformed);
          } else {
            unmapped = true;
          }
        }
      }
      if (rules.length > 2000 || pictures.length > 100) {
        throw PdfWordFailure('page-too-complex', page: i + 1);
      }
      result.add(
        PdfWordPageInfo(
          crop.width,
          crop.height,
          page.rotation,
          rules,
          pictures,
          unmapped,
        ),
      );
    }
    return result;
  } on CosPasswordException {
    throw const PdfWordFailure('password-required-or-incorrect');
  } on PdfWordFailure {
    rethrow;
  } on Object {
    throw const PdfWordFailure('invalid-or-unsupported-pdf');
  }
}

WordBox rotatePdfWordBox(
  WordBox box,
  double width,
  double height,
  int rotation,
) => switch (rotation) {
  90 => WordBox(height - box.bottom, box.left, box.height, box.width),
  180 => WordBox(width - box.right, height - box.bottom, box.width, box.height),
  270 => WordBox(box.top, width - box.right, box.height, box.width),
  _ => box,
};

bool usablePdfWordText(List<WordGlyph> glyphs) {
  final text = glyphs.map((g) => g.text).join();
  final codes = text.runes.where((r) => r > 32).toList();
  if (codes.isEmpty) return false;
  final bad = codes
      .where(
        (r) => r == 0xFFFD || r == 0 || r < 32 || (r >= 0xE000 && r <= 0xF8FF),
      )
      .length;
  return bad == 0 &&
      glyphs
              .where(
                (g) =>
                    g.text.trim().isNotEmpty &&
                    g.box.width > 0 &&
                    g.box.height > 0 &&
                    g.box.left.isFinite &&
                    g.box.top.isFinite,
              )
              .length >=
          math.max(
            1,
            glyphs.where((g) => g.text.trim().isNotEmpty).length * .85,
          );
}

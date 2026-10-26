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

/// Detects explicit Unicode math symbols without treating every Latin letter,
/// digit, or punctuation mark as an equation. This is only a fidelity signal:
/// the converter keeps the symbols as editable Unicode text and does not
/// invent OMML structure from PDF paint order.
bool containsMathematicalSymbols(Iterable<WordGlyph> glyphs) {
  for (final rune in glyphs.expand((g) => g.text.runes)) {
    if ((rune >= 0x2190 && rune <= 0x21ff) ||
        (rune >= 0x2200 && rune <= 0x22ff) ||
        (rune >= 0x27c0 && rune <= 0x27ef) ||
        (rune >= 0x2980 && rune <= 0x29ff) ||
        (rune >= 0x1d400 && rune <= 0x1d7ff) ||
        const {
          0x00b1,
          0x00d7,
          0x00f7,
          0x00b2,
          0x00b3,
          0x2070,
          0x2071,
          0x2074,
          0x2075,
          0x2076,
          0x2077,
          0x2078,
          0x2079,
          0x2080,
          0x2081,
          0x2082,
          0x2083,
          0x2084,
          0x2085,
          0x2086,
          0x2087,
          0x2088,
          0x2089,
        }.contains(rune)) {
      return true;
    }
  }
  return false;
}

/// Conservative signal for an uncertain OCR result that looks like an
/// equation. It is only used to choose image preservation over dubious text;
/// it is not an equation parser and never creates OMML.
bool looksLikeMathExpression(Iterable<WordGlyph> glyphs) {
  final text = glyphs.map((g) => g.text).join().replaceAll(RegExp(r'\s+'), '');
  if (text.isEmpty || text.length > 160) return false;
  if (containsMathematicalSymbols(glyphs)) return true;
  return RegExp(r'[A-Za-z0-9]').hasMatch(text) &&
      RegExp(r'[=+*/^_<>]').hasMatch(text);
}

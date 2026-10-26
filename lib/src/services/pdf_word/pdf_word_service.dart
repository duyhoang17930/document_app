import 'dart:io';
import 'package:flutter/foundation.dart' show compute;
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:pdfrx/pdfrx.dart';
import 'pdf_word_model.dart';
import 'pdf_word_source.dart';
import 'pdf_word_layout.dart';
import 'pdf_word_ocr.dart';
import 'pdf_word_writer.dart';
export 'pdf_word_model.dart';

class PdfWordService {
  const PdfWordService({
    this.ocr = const NativePdfWordOcr(),
    this.deadline = const Duration(minutes: 20),
    this.initialize,
  });
  final PdfWordOcr ocr;
  final Duration deadline;
  final Future<void> Function()? initialize;

  Future<PdfWordResult> convert(
    String path, {
    String password = '',
    PdfWordCancellation? cancellation,
    void Function(PdfWordProgress)? onProgress,
  }) async {
    final cancel = cancellation ?? PdfWordCancellation();
    final clock = Stopwatch()..start();
    var stage = PdfWordStage.analyzing;
    int? currentPage;
    void check() {
      cancel.check();
      if (clock.elapsed > deadline) {
        throw PdfWordFailure('deadline-exceeded', page: currentPage);
      }
    }

    void report(PdfWordStage value, int completed, int? total) {
      check();
      stage = value;
      onProgress?.call(
        PdfWordProgress(
          value,
          completedPages: completed,
          totalPages: total,
          page: currentPage,
        ),
      );
    }

    PdfDocument? document;
    try {
      check();
      report(PdfWordStage.analyzing, 0, null);
      final info = await compute(_analyze, (path, password));
      check();
      await (initialize ?? pdfrxFlutterInitialize)();
      var supplied = false;
      document = await PdfDocument.openFile(
        path,
        passwordProvider: () {
          if (supplied) return null;
          supplied = true;
          return password;
        },
        firstAttemptByEmptyPassword: password.isEmpty,
      );
      check();
      if (document.pages.length != info.length) {
        throw const PdfWordFailure('page-count-mismatch');
      }
      final output = <WordPage>[], kinds = <PdfWordPageKind>[];
      final warnings = <String>{
        'layout-reflows',
        'font-substitution',
        'complex-tables-and-vector-limit',
        'headers-footers-remain-in-body',
        'style-inference-limited',
      };
      var mediaBytes = 0, totalGlyphs = 0;
      for (var index = 0; index < info.length; index++) {
        currentPage = index + 1;
        report(PdfWordStage.analyzing, index, info.length);
        final page = document.pages[index], meta = info[index];
        final raw = await page.loadText();
        check();
        if (raw == null) {
          throw PdfWordFailure('text-extraction-failed', page: currentPage);
        }
        final glyphs = <WordGlyph>[];
        // PDFium returns one rect per Unicode scalar (not per UTF-16 unit).
        final codes = raw.fullText.runes.toList();
        if (codes.length != raw.charRects.length || codes.length > 200000) {
          throw PdfWordFailure('invalid-text-geometry', page: currentPage);
        }
        for (var i = 0; i < codes.length; i++) {
          final c = codes[i], box = raw.charRects[i];
          if (c == 10 || c == 13 || c == 0) continue;
          if (c == 32 || c == 9 || c == 160) {
            if (glyphs.isNotEmpty) {
              final previous = glyphs.removeLast();
              glyphs.add(
                WordGlyph(
                  '${previous.text}${String.fromCharCode(c)}',
                  previous.box,
                ),
              );
            }
            continue;
          }
          final geometry = rotatePdfWordBox(
            WordBox(box.left, meta.height - box.top, box.width, box.height),
            meta.width,
            meta.height,
            meta.rotation,
          );
          glyphs.add(WordGlyph(String.fromCharCode(c), geometry));
        }
        final good =
            usablePdfWordText(glyphs) &&
            !codes.any(
              (r) => r == 0 || (r < 32 && r != 9 && r != 10 && r != 13),
            );
        final hasRawText = raw.fullText.trim().isNotEmpty;
        var kind = good
            ? (meta.pictures.isEmpty
                  ? PdfWordPageKind.text
                  : PdfWordPageKind.mixed)
            : (hasRawText ? PdfWordPageKind.damagedText : PdfWordPageKind.scan);
        final pictures = <WordPicture>[];
        if (!good) {
          final raster = await _render(page, cancel);
          check();
          if (raster.blank) {
            if (hasRawText) {
              throw PdfWordFailure('text-layer-not-visible', page: currentPage);
            }
            kind = PdfWordPageKind.blank;
            glyphs.clear();
          } else {
            if (!ocr.supported) {
              mediaBytes = _addImageFallback(
                pictures,
                WordBox(0, 0, page.width, page.height),
                raster.png,
                mediaBytes,
                warnings,
                'ocr-unavailable-image-fallback',
              );
            } else {
              report(PdfWordStage.recognizing, index, info.length);
              final recognized = await ocr.recognize(
                raster.png,
                raster.width,
                raster.height,
                page.width,
                page.height,
                cancel,
              );
              check();
              if (recognized.glyphs.isEmpty ||
                  (recognized.lowConfidence &&
                      looksLikeMathExpression(recognized.glyphs))) {
                mediaBytes = _addImageFallback(
                  pictures,
                  WordBox(0, 0, page.width, page.height),
                  raster.png,
                  mediaBytes,
                  warnings,
                  recognized.glyphs.isEmpty
                      ? 'ocr-empty-image-fallback'
                      : 'ocr-low-confidence-math-image-fallback',
                );
              } else {
                glyphs
                  ..clear()
                  ..addAll(recognized.glyphs);
                warnings.add('ocr-check-text');
                if (recognized.lowConfidence) {
                  warnings.add('ocr-low-confidence');
                }
                if (meta.pictures.isNotEmpty || meta.hasUnmappedGraphics) {
                  warnings.add('ocr-page-graphics-not-reconstructed');
                }
              }
            }
          }
        } else {
          for (final box in meta.pictures) {
            check();
            if (box.width < 2 || box.height < 2) continue;
            // Never embed a screenshot behind/alongside extracted text.
            if (glyphs.any(
              (g) => g.text.trim().isNotEmpty && box.overlaps(g.box),
            )) {
              warnings.add('overlapping-image-not-copied');
              continue;
            }
            final raster = await _render(page, cancel, box: box);
            check();
            if (box.width * box.height > page.width * page.height * .15) {
              if (!ocr.supported) {
                mediaBytes = _addImageFallback(
                  pictures,
                  box,
                  raster.png,
                  mediaBytes,
                  warnings,
                  'ocr-unavailable-image-fallback',
                );
                continue;
              }
              report(PdfWordStage.recognizing, index, info.length);
              final recognized = await ocr.recognize(
                raster.png,
                raster.width,
                raster.height,
                box.width,
                box.height,
                cancel,
              );
              check();
              if (recognized.glyphs.isNotEmpty &&
                  !(recognized.lowConfidence &&
                      looksLikeMathExpression(recognized.glyphs))) {
                glyphs.addAll(
                  recognized.glyphs.map(
                    (g) => WordGlyph(
                      g.text,
                      WordBox(
                        g.box.left + box.left,
                        g.box.top + box.top,
                        g.box.width,
                        g.box.height,
                      ),
                      wordBoundary: g.wordBoundary,
                    ),
                  ),
                );
                warnings.add('ocr-check-text');
                if (recognized.lowConfidence) {
                  warnings.add('ocr-low-confidence');
                }
                warnings.add('ocr-region-graphics-not-reconstructed');
                continue;
              }
              if (recognized.glyphs.isNotEmpty) {
                mediaBytes = _addImageFallback(
                  pictures,
                  box,
                  raster.png,
                  mediaBytes,
                  warnings,
                  'ocr-low-confidence-math-image-fallback',
                );
                continue;
              }
              mediaBytes = _addImageFallback(
                pictures,
                box,
                raster.png,
                mediaBytes,
                warnings,
                'ocr-empty-image-fallback',
              );
              continue;
            }
            mediaBytes += raster.png.length;
            if (mediaBytes > 64 * 1024 * 1024) {
              throw const PdfWordFailure('output-media-limit');
            }
            pictures.add(WordPicture(box, raster.png));
          }
        }
        if (meta.hasUnmappedGraphics) warnings.add('unmapped-graphics');
        if (containsMathematicalSymbols(glyphs)) {
          warnings.add('math-symbols-kept-as-text');
        }
        totalGlyphs += glyphs.length;
        if (totalGlyphs > 2000000) {
          throw const PdfWordFailure('text-resource-limit');
        }
        final width = page.width, height = page.height;
        if (!width.isFinite ||
            !height.isFinite ||
            width < 72 ||
            height < 72 ||
            width > 1584 ||
            height > 1584) {
          throw PdfWordFailure('unsupported-page-size', page: currentPage);
        }
        // The PDF native handle stays here; only plain model values go to workers.
        final rules = meta.rules;
        final blocks = await compute(_layout, (
          glyphs,
          width,
          rules,
          pictures,
          meta.rotation,
        ));
        check();
        output.add(WordPage(width, height, kind, blocks));
        kinds.add(kind);
        report(PdfWordStage.analyzing, index + 1, info.length);
      }
      report(PdfWordStage.building, info.length, info.length);
      final bytes = await compute(buildPdfWordDocument, output);
      check();
      return PdfWordResult(bytes, kinds, warnings.toList()..sort());
    } on PdfWordCancelled {
      rethrow;
    } on PdfWordFailure {
      rethrow;
    } on PdfPasswordException {
      throw const PdfWordFailure('password-required-or-incorrect');
    } on FileSystemException {
      throw const PdfWordFailure('file-unavailable');
    } on Object catch (error, stack) {
      cancel.check();
      throw PdfWordFailure(
        '${stage.name}-failed',
        page: currentPage,
        cause: error,
        originalStack: stack,
      );
    } finally {
      await document?.dispose();
    }
  }
}

int _addImageFallback(
  List<WordPicture> pictures,
  WordBox box,
  Uint8List png,
  int mediaBytes,
  Set<String> warnings,
  String warning,
) {
  final nextBytes = mediaBytes + png.length;
  if (nextBytes > 64 * 1024 * 1024) {
    throw const PdfWordFailure('output-media-limit');
  }
  pictures.add(WordPicture(box, png));
  warnings.add(warning);
  return nextBytes;
}

class _Raster {
  const _Raster(this.png, this.width, this.height, this.blank);
  final Uint8List png;
  final int width, height;
  final bool blank;
}

Future<_Raster> _render(
  PdfPage page,
  PdfWordCancellation cancel, {
  WordBox? box,
}) async {
  cancel.check();
  final scale = math.min(3.0, math.min(3000 / page.width, 3000 / page.height));
  final area = box ?? WordBox(0, 0, page.width, page.height);
  final token = page.createCancellationToken();
  final remove = cancel.listen(token.cancel);
  PdfImage? rendered;
  try {
    rendered = await page.render(
      x: (area.left * scale).round(),
      y: (area.top * scale).round(),
      width: (area.width * scale).ceil().clamp(1, 3000),
      height: (area.height * scale).ceil().clamp(1, 3000),
      fullWidth: page.width * scale,
      fullHeight: page.height * scale,
      cancellationToken: token,
    );
  } finally {
    remove();
  }
  if (rendered == null) {
    cancel.check();
    throw const PdfWordFailure('page-render-failed');
  }
  try {
    cancel.check();
    final width = rendered.width,
        height = rendered.height,
        pixels = Uint8List.fromList(rendered.pixels);
    return await compute(_encodeRaster, (pixels, width, height));
  } finally {
    rendered.dispose();
  }
}

List<PdfWordPageInfo> _analyze((String, String) args) =>
    analyzePdfWordSource(args.$1, args.$2);
List<WordBlock> _layout(
  (List<WordGlyph>, double, List<WordBox>, List<WordPicture>, int) args,
) => reconstructWordPage(
  args.$1,
  args.$2,
  rules: args.$3,
  pictures: args.$4,
  rotation: args.$5,
);
_Raster _encodeRaster((Uint8List, int, int) args) {
  final (pixels, width, height) = args;
  var dark = 0;
  for (var i = 0; i + 3 < pixels.length; i += 4) {
    if (pixels[i] < 240 || pixels[i + 1] < 240 || pixels[i + 2] < 240) dark++;
  }
  final image = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: pixels.buffer,
    numChannels: 4,
    order: img.ChannelOrder.bgra,
  );
  return _Raster(
    Uint8List.fromList(img.encodePng(image)),
    width,
    height,
    dark == 0,
  );
}

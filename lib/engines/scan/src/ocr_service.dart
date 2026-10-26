import 'dart:io';
import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_tesseract_ocr/flutter_tesseract_ocr.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:pdf_document/pdf_document.dart' as parsed_pdf;
import 'package:pdfrx/pdfrx.dart';
import 'package:xml/xml.dart';

enum OcrLanguage {
  english('eng'),
  vietnamese('vie'),
  englishVietnamese('eng+vie');

  const OcrLanguage(this.tesseractCode);

  final String tesseractCode;
}

final class OcrImagePage {
  const OcrImagePage({
    required this.bytes,
    required this.name,
    required this.pageIndex,
  });

  final Uint8List bytes;
  final String name;
  final int pageIndex;
}

final class OcrTextLine {
  const OcrTextLine({
    required this.text,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final String text;
  final double left;
  final double top;
  final double width;
  final double height;

  OcrTextLine copyWith({String? text}) => OcrTextLine(
    text: text ?? this.text,
    left: left,
    top: top,
    width: width,
    height: height,
  );
}

final class OcrPageResult {
  const OcrPageResult({
    required this.pageIndex,
    required this.text,
    required this.lines,
    required this.imageWidth,
    required this.imageHeight,
    this.hasTextGeometry = true,
  });

  final int pageIndex;
  final String text;
  final List<OcrTextLine> lines;
  final int imageWidth;
  final int imageHeight;
  final bool hasTextGeometry;

  OcrPageResult copyWithText(String value) {
    final unchanged = value.trim() == text.trim();
    return OcrPageResult(
      pageIndex: pageIndex,
      text: value,
      lines: unchanged
          ? lines
          : _reflowLines(value, lines, imageWidth, imageHeight),
      imageWidth: imageWidth,
      imageHeight: imageHeight,
      hasTextGeometry: hasTextGeometry && unchanged,
    );
  }
}

final class OcrFailure implements Exception {
  const OcrFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

final class OcrCancelled extends OcrFailure {
  const OcrCancelled() : super('OCR was cancelled.');
}

final class _OcrTimedOut extends OcrFailure {
  const _OcrTimedOut(this.settled) : super('Offline OCR timed out.');

  final Future<void> settled;
}

abstract interface class OcrBackend {
  bool get supportsHocr;
  Future<String> recognize(
    String path,
    String language, {
    required bool hocr,
    bool Function()? isCancelled,
  });
}

class TesseractOcrBackend implements OcrBackend {
  const TesseractOcrBackend();
  @override
  bool get supportsHocr => !Platform.isIOS;
  @override
  Future<String> recognize(
    String path,
    String language, {
    required bool hocr,
    bool Function()? isCancelled,
  }) {
    // The Android plugin owns one mutable TessBaseAPI shared by both tools.
    final result = _nativeQueue.then((_) {
      if (isCancelled?.call() ?? false) throw const OcrCancelled();
      return hocr
          ? FlutterTesseractOcr.extractHocr(
              path,
              language: language,
              args: const {'psm': '3', 'preserve_interword_spaces': '1'},
            )
          : FlutterTesseractOcr.extractText(
              path,
              language: language,
              args: const {'psm': '3', 'preserve_interword_spaces': '1'},
            );
    });
    _nativeQueue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return result;
  }

  static Future<void> _nativeQueue = Future<void>.value();
}

final class OcrPdfTextResult {
  const OcrPdfTextResult({required this.pages});

  final List<OcrPageResult> pages;
}

final class OcrPdfRasterOptions {
  const OcrPdfRasterOptions({
    this.dpi = 144,
    this.maxDimension = 2400,
    this.maxPixelsPerPage = 12 * 1000 * 1000,
    this.maxTotalPixels = 120 * 1000 * 1000,
    this.maxTotalEncodedBytes = 192 * 1024 * 1024,
  });

  final int dpi;
  final int maxDimension;
  final int maxPixelsPerPage;
  final int maxTotalPixels;
  final int maxTotalEncodedBytes;
}

final class OfflineOcrService {
  const OfflineOcrService({
    this.backend = const TesseractOcrBackend(),
    this.temporaryDirectory,
    this.recognitionTimeout = const Duration(minutes: 2),
  });
  final OcrBackend backend;
  final Directory? temporaryDirectory;
  final Duration recognitionTimeout;

  static const _temporaryPrefix = 'document-app-ocr-';

  bool get isSupported =>
      backend is! TesseractOcrBackend ||
      (!kIsWeb && (Platform.isAndroid || Platform.isIOS));

  static Future<void> cleanupStaleTemporaryFiles({
    Duration maxAge = const Duration(hours: 24),
  }) async {
    try {
      final temp = await getTemporaryDirectory();
      final cutoff = DateTime.now().subtract(maxAge);
      await for (final entity in temp.list(followLinks: false)) {
        final segments = entity.uri.pathSegments
            .where((segment) => segment.isNotEmpty)
            .toList();
        if (entity is! Directory ||
            segments.isEmpty ||
            !segments.last.startsWith(_temporaryPrefix)) {
          continue;
        }
        if ((await entity.stat()).modified.isBefore(cutoff)) {
          await entity.delete(recursive: true);
        }
      }
    } on Object {
      // OCR orphan cleanup must never block app startup.
    }
  }

  Future<List<OcrPageResult>> recognizeImages(
    List<OcrImagePage> pages, {
    OcrLanguage language = OcrLanguage.english,
    void Function(int completed, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    if (!isSupported) {
      throw const OcrFailure('Offline OCR is supported on Android and iOS.');
    }
    if (pages.isEmpty) throw const OcrFailure('No pages were selected.');
    if (pages.length > 100 ||
        pages.fold<int>(0, (total, page) => total + page.bytes.length) >
            192 * 1024 * 1024) {
      throw const OcrFailure('The OCR batch is too large to process safely.');
    }
    final results = <OcrPageResult>[];
    for (var index = 0; index < pages.length; index++) {
      if (isCancelled?.call() ?? false) throw const OcrCancelled();
      results.add(
        await _recognizePage(pages[index], language, isCancelled: isCancelled),
      );
      onProgress?.call(index + 1, pages.length);
    }
    return results;
  }

  /// Returns text already embedded in a born-digital PDF. A null result means
  /// that one or more pages need OCR and should follow the raster path.
  Future<OcrPdfTextResult?> extractEmbeddedPdfText(
    Uint8List bytes, {
    String password = '',
  }) async {
    try {
      final pages = await Isolate.run(
        () => _extractEmbeddedPdfText((bytes: bytes, password: password)),
      );
      return pages == null ? null : OcrPdfTextResult(pages: pages);
    } on Object {
      return null;
    }
  }

  Future<List<OcrImagePage>> rasterizePdf(
    Uint8List bytes, {
    int? maxPages,
    String password = '',
    OcrPdfRasterOptions options = const OcrPdfRasterOptions(),
    void Function(int completed, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    if (!isSupported) {
      throw const OcrFailure('Offline OCR is supported on Android and iOS.');
    }
    if (options.dpi <= 0 ||
        options.maxDimension <= 0 ||
        options.maxPixelsPerPage <= 0 ||
        options.maxTotalPixels <= 0 ||
        options.maxTotalEncodedBytes <= 0) {
      throw const OcrFailure('The OCR raster limits are invalid.');
    }
    late final PdfDocument document;
    try {
      document = await PdfDocument.openData(
        bytes,
        passwordProvider: () => password,
        firstAttemptByEmptyPassword: password.isEmpty,
      );
    } on Object catch (error) {
      throw OcrFailure('Could not read the PDF for OCR: $error');
    }
    try {
      final pages = <OcrImagePage>[];
      if (maxPages != null && document.pages.length > maxPages) {
        throw OcrFailure(
          'This PDF has ${document.pages.length} pages; the requested limit is $maxPages. Split it before OCR.',
        );
      }
      if (document.pages.length > 100) {
        throw const OcrFailure('Offline OCR supports at most 100 PDF pages.');
      }
      final count = document.pages.length;
      var totalPixels = 0;
      var totalEncodedBytes = 0;
      for (var index = 0; index < count; index++) {
        if (isCancelled?.call() ?? false) throw const OcrCancelled();
        final page = document.pages[index];
        final requestedScale = options.dpi / 72;
        final scale = <double>[
          requestedScale,
          options.maxDimension / page.width,
          options.maxDimension / page.height,
        ].reduce((value, next) => value < next ? value : next);
        final width = (page.width * scale).round().clamp(
          1,
          options.maxDimension,
        );
        final height = (page.height * scale).round().clamp(
          1,
          options.maxDimension,
        );
        final pixels = width * height;
        if (pixels > options.maxPixelsPerPage ||
            totalPixels + pixels > options.maxTotalPixels) {
          throw const OcrFailure(
            'This PDF is too large to process safely for offline OCR.',
          );
        }
        totalPixels += pixels;
        final rendered = await page.render(
          fullWidth: width.toDouble(),
          fullHeight: height.toDouble(),
        );
        if (rendered == null) {
          throw const OcrFailure('Could not render PDF page.');
        }
        try {
          final image = img.Image.fromBytes(
            width: rendered.width,
            height: rendered.height,
            bytes: rendered.pixels.buffer,
            numChannels: 4,
            order: img.ChannelOrder.bgra,
          );
          final encoded = Uint8List.fromList(img.encodePng(image));
          totalEncodedBytes += encoded.length;
          if (totalEncodedBytes > options.maxTotalEncodedBytes) {
            throw const OcrFailure(
              'The rendered PDF pages use too much memory for offline OCR.',
            );
          }
          pages.add(
            OcrImagePage(
              bytes: encoded,
              name: 'page-${index + 1}.png',
              pageIndex: index,
            ),
          );
        } finally {
          rendered.dispose();
        }
        if (isCancelled?.call() ?? false) throw const OcrCancelled();
        onProgress?.call(index + 1, count);
      }
      return pages;
    } finally {
      await document.dispose();
    }
  }

  Future<OcrPageResult> _recognizePage(
    OcrImagePage page,
    OcrLanguage language, {
    bool Function()? isCancelled,
  }) async {
    if (isCancelled?.call() ?? false) throw const OcrCancelled();
    if (page.bytes.isEmpty || page.bytes.length > 64 * 1024 * 1024) {
      throw const OcrFailure('The OCR image is empty or too large.');
    }
    final decoder = img.findDecoderForData(page.bytes);
    final metadata = decoder?.startDecode(page.bytes);
    if (metadata == null ||
        metadata.width <= 0 ||
        metadata.height <= 0 ||
        metadata.width * metadata.height > 40 * 1000 * 1000) {
      throw const OcrFailure('The OCR image dimensions are not safe.');
    }
    final tempRoot = temporaryDirectory ?? await getTemporaryDirectory();
    final operationDirectory = await tempRoot.createTemp(_temporaryPrefix);
    var deferCleanup = false;
    Future<void> cleanup() async {
      try {
        if (await operationDirectory.exists()) {
          await operationDirectory.delete(recursive: true);
        }
      } on Object {
        // Temporary OCR input cleanup is best-effort.
      }
    }

    final file = File(
      '${operationDirectory.path}${Platform.pathSeparator}input.png',
    );
    await file.writeAsBytes(page.bytes, flush: true);
    try {
      final decoded = img.decodeImage(page.bytes);
      if (decoded == null) {
        throw const OcrFailure('The image could not be decoded.');
      }
      final hocr = backend.supportsHocr
          ? await _recognizeSafely(
              file.path,
              language,
              hocr: true,
              isCancelled: isCancelled,
            )
          : '';
      final parsed = _parseHocr(
        hocr,
        page.pageIndex,
        decoded.width,
        decoded.height,
      );
      if (parsed.text.trim().isNotEmpty) return parsed;
      if (isCancelled?.call() ?? false) throw const OcrCancelled();

      // Tesseract's normal preprocessing can fail completely on uneven page
      // illumination. Retry only an empty result with a locally normalized
      // OCR copy; the original scan remains untouched for PDF export.
      if (backend.supportsHocr) {
        final enhanced = await Isolate.run(
          () => _normalizeUnevenLighting(page.bytes),
        );
        final enhancedFile = File(
          '${operationDirectory.path}${Platform.pathSeparator}enhanced.png',
        );
        await enhancedFile.writeAsBytes(enhanced, flush: true);
        final enhancedHocr = await _recognizeSafely(
          enhancedFile.path,
          language,
          hocr: true,
          isCancelled: isCancelled,
        );
        final enhancedImage = img.decodeImage(enhanced);
        final enhancedResult = _parseHocr(
          enhancedHocr,
          page.pageIndex,
          enhancedImage?.width ?? decoded.width,
          enhancedImage?.height ?? decoded.height,
        );
        if (enhancedResult.text.trim().isNotEmpty) {
          return _scaleResult(enhancedResult, decoded.width, decoded.height);
        }
      }

      final text = await _recognizeSafely(
        file.path,
        language,
        hocr: false,
        isCancelled: isCancelled,
      );
      return OcrPageResult(
        pageIndex: page.pageIndex,
        text: text.trim(),
        lines: _reflowLines(text, const [], decoded.width, decoded.height),
        imageWidth: decoded.width,
        imageHeight: decoded.height,
        hasTextGeometry: false,
      );
    } on _OcrTimedOut catch (error) {
      deferCleanup = true;
      unawaited(error.settled.whenComplete(cleanup));
      throw OcrFailure(error.message);
    } on OcrFailure {
      rethrow;
    } on Object catch (error) {
      throw OcrFailure('OCR failed for ${page.name}: $error');
    } finally {
      if (!deferCleanup) await cleanup();
    }
  }

  OcrPageResult _scaleResult(OcrPageResult result, int width, int height) {
    if (result.imageWidth == width && result.imageHeight == height) {
      return result;
    }
    final scaleX = width / result.imageWidth;
    final scaleY = height / result.imageHeight;
    return OcrPageResult(
      pageIndex: result.pageIndex,
      text: result.text,
      lines: [
        for (final line in result.lines)
          OcrTextLine(
            text: line.text,
            left: line.left * scaleX,
            top: line.top * scaleY,
            width: line.width * scaleX,
            height: line.height * scaleY,
          ),
      ],
      imageWidth: width,
      imageHeight: height,
      hasTextGeometry: result.hasTextGeometry,
    );
  }

  Future<String> _recognizeSafely(
    String path,
    OcrLanguage language, {
    required bool hocr,
    bool Function()? isCancelled,
  }) async {
    if (isCancelled?.call() ?? false) throw const OcrCancelled();
    final operation = backend.recognize(
      path,
      language.tesseractCode,
      hocr: hocr,
      isCancelled: isCancelled,
    );
    try {
      final value = await operation.timeout(recognitionTimeout);
      if (isCancelled?.call() ?? false) throw const OcrCancelled();
      return value;
    } on TimeoutException {
      // The plugin exposes no native cancel API. Return control to the UI but
      // keep the input alive until the queued/running native call settles.
      final settled = operation.then<void>(
        (_) {},
        onError: (Object _, StackTrace __) {},
      );
      throw _OcrTimedOut(settled);
    }
  }

  OcrPageResult _parseHocr(
    String hocr,
    int pageIndex,
    int imageWidth,
    int imageHeight,
  ) {
    try {
      final document = XmlDocument.parse(hocr);
      final boxes = <OcrTextLine>[];
      final textLines = <String>[];
      for (final element in document.findAllElements('span')) {
        final classes = element.getAttribute('class') ?? '';
        if (!classes.split(RegExp(r'\s+')).contains('ocr_line')) continue;
        final lineText = element.innerText.trim();
        if (lineText.isEmpty) continue;
        textLines.add(lineText);
        var foundWords = false;
        for (final word in element.descendantElements) {
          final wordClasses = word.getAttribute('class') ?? '';
          if (!wordClasses.split(RegExp(r'\s+')).contains('ocrx_word')) {
            continue;
          }
          final wordBox = _parseBox(word.getAttribute('title'));
          final wordText = word.innerText.trim();
          if (wordBox == null || wordText.isEmpty) continue;
          foundWords = true;
          boxes.add(
            OcrTextLine(
              text: wordText,
              left: wordBox.$1,
              top: wordBox.$2,
              width: wordBox.$3,
              height: wordBox.$4,
            ),
          );
        }
        if (!foundWords) {
          final lineBox = _parseBox(element.getAttribute('title'));
          if (lineBox != null) {
            boxes.add(
              OcrTextLine(
                text: lineText,
                left: lineBox.$1,
                top: lineBox.$2,
                width: lineBox.$3,
                height: lineBox.$4,
              ),
            );
          }
        }
      }
      final text = textLines.join('\n');
      return OcrPageResult(
        pageIndex: pageIndex,
        text: text,
        lines: boxes,
        imageWidth: imageWidth,
        imageHeight: imageHeight,
        hasTextGeometry: true,
      );
    } on Object {
      return OcrPageResult(
        pageIndex: pageIndex,
        text: '',
        lines: const [],
        imageWidth: imageWidth,
        imageHeight: imageHeight,
        hasTextGeometry: true,
      );
    }
  }

  (double, double, double, double)? _parseBox(String? title) {
    if (title == null) return null;
    final match = RegExp(
      r'\bbbox\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)',
    ).firstMatch(title);
    if (match == null) return null;
    final values = [for (var i = 1; i <= 4; i++) double.parse(match.group(i)!)];
    return (values[0], values[1], values[2] - values[0], values[3] - values[1]);
  }
}

List<OcrPageResult>? _extractEmbeddedPdfText(
  ({Uint8List bytes, String password}) input,
) {
  final document = parsed_pdf.PdfDocument.open(
    input.bytes,
    password: input.password,
  );
  if (document.pageCount < 1 || document.pageCount > 100) return null;
  final pages = <OcrPageResult>[];
  for (var pageIndex = 0; pageIndex < document.pageCount; pageIndex++) {
    final page = document.page(pageIndex);
    final crop = page.cropBox;
    final elements = parsed_pdf.PdfPageElements.of(
      document,
      pageIndex,
    ).elements;
    final candidates = elements
        .where(
          (element) =>
              element.kind == parsed_pdf.PdfElementKind.text &&
              element.bounds != null &&
              _isUsableEmbeddedText(element.text),
        )
        .toList();
    final meaningfulCharacters = candidates
        .map((element) => element.text ?? '')
        .join()
        .runes
        .where((rune) => rune > 32)
        .length;
    final hasLargePageImage = elements.any((element) {
      final bounds = element.bounds;
      return bounds != null &&
          (element.kind == parsed_pdf.PdfElementKind.image ||
              element.kind == parsed_pdf.PdfElementKind.inlineImage) &&
          bounds.width * bounds.height >= crop.width * crop.height * .5;
    });
    if (meaningfulCharacters < 16 ||
        (hasLargePageImage && meaningfulCharacters < 100)) {
      return null;
    }
    candidates.sort(
      (first, second) => second.bounds!.top.compareTo(first.bounds!.top),
    );
    final rows = <List<parsed_pdf.PdfContentElement>>[];
    for (final element in candidates) {
      if (rows.isEmpty) {
        rows.add([element]);
        continue;
      }
      final anchor = rows.last.first.bounds!;
      final box = element.bounds!;
      final tolerance =
          (anchor.height > box.height ? anchor.height : box.height) * .6;
      if ((anchor.top - box.top).abs() <= tolerance) {
        rows.last.add(element);
      } else {
        rows.add([element]);
      }
    }
    final lines = <OcrTextLine>[];
    for (final row in rows) {
      row.sort(
        (first, second) => first.bounds!.left.compareTo(second.bounds!.left),
      );
      final left = row
          .map((element) => element.bounds!.left)
          .reduce((value, next) => value < next ? value : next);
      final right = row
          .map((element) => element.bounds!.right)
          .reduce((value, next) => value > next ? value : next);
      final top = row
          .map((element) => element.bounds!.top)
          .reduce((value, next) => value > next ? value : next);
      final bottom = row
          .map((element) => element.bounds!.bottom)
          .reduce((value, next) => value < next ? value : next);
      lines.add(
        OcrTextLine(
          text: row.map((element) => element.text!.trim()).join(' '),
          left: (left - crop.left).clamp(0, crop.width).toDouble(),
          top: (crop.top - top).clamp(0, crop.height).toDouble(),
          width: (right - left).clamp(1, crop.width).toDouble(),
          height: (top - bottom).clamp(1, crop.height).toDouble(),
        ),
      );
    }
    pages.add(
      OcrPageResult(
        pageIndex: pageIndex,
        text: lines.map((line) => line.text).join('\n'),
        lines: lines,
        imageWidth: crop.width.round().clamp(1, 100000),
        imageHeight: crop.height.round().clamp(1, 100000),
        hasTextGeometry: true,
      ),
    );
  }
  return pages;
}

bool _isUsableEmbeddedText(String? value) {
  if (value == null) return false;
  final runes = value.trim().runes.where((rune) => rune > 32).toList();
  if (runes.isEmpty) return false;
  final invalid = runes.where(
    (rune) => rune == 0xfffd || (rune >= 0xe000 && rune <= 0xf8ff),
  );
  return invalid.length / runes.length < .1;
}

Uint8List _normalizeUnevenLighting(Uint8List bytes) {
  var decoded = img.decodeImage(bytes);
  if (decoded == null) return bytes;
  const maxSide = 2400;
  if (decoded.width > maxSide || decoded.height > maxSide) {
    final scale =
        maxSide /
        (decoded.width > decoded.height ? decoded.width : decoded.height);
    decoded = img.copyResize(
      decoded,
      width: (decoded.width * scale).round(),
      height: (decoded.height * scale).round(),
      interpolation: img.Interpolation.linear,
    );
  }
  final gray = img.grayscale(decoded);
  final stride = gray.width + 1;
  final integral = Uint32List(stride * (gray.height + 1));
  for (var y = 0; y < gray.height; y++) {
    var rowSum = 0;
    final previousRow = y * stride;
    final currentRow = (y + 1) * stride;
    for (var x = 0; x < gray.width; x++) {
      rowSum += gray.getPixel(x, y).r.toInt();
      integral[currentRow + x + 1] = integral[previousRow + x + 1] + rowSum;
    }
  }
  final radius = ((gray.width > gray.height ? gray.width : gray.height) ~/ 36)
      .clamp(24, 64);
  for (final pixel in gray) {
    final left = (pixel.x - radius).clamp(0, gray.width - 1);
    final right = (pixel.x + radius).clamp(0, gray.width - 1);
    final top = (pixel.y - radius).clamp(0, gray.height - 1);
    final bottom = (pixel.y + radius).clamp(0, gray.height - 1);
    final count = (right - left + 1) * (bottom - top + 1);
    final sum =
        integral[(bottom + 1) * stride + right + 1] -
        integral[top * stride + right + 1] -
        integral[(bottom + 1) * stride + left] +
        integral[top * stride + left];
    final localBackground = sum / count;
    final corrected = (pixel.r - localBackground + 224).clamp(0, 255);
    pixel
      ..r = corrected
      ..g = corrected
      ..b = corrected;
  }
  return Uint8List.fromList(img.encodePng(gray));
}

List<OcrTextLine> _reflowLines(
  String text,
  List<OcrTextLine> original,
  int imageWidth,
  int imageHeight,
) {
  final values = text
      .split('\n')
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .toList();
  if (values.isEmpty) return const [];
  final lineHeight = imageHeight / values.length;
  return [
    for (var index = 0; index < values.length; index++)
      OcrTextLine(
        text: values[index],
        left: index < original.length ? original[index].left : 0,
        top: index < original.length ? original[index].top : index * lineHeight,
        width: index < original.length
            ? original[index].width
            : imageWidth.toDouble(),
        height: index < original.length ? original[index].height : lineHeight,
      ),
  ];
}

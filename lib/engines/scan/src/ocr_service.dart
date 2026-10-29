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
    this.confidence,
  });

  final String text;
  final double left;
  final double top;
  final double width;
  final double height;
  final double? confidence;

  OcrTextLine copyWith({String? text}) => OcrTextLine(
    text: text ?? this.text,
    left: left,
    top: top,
    width: width,
    height: height,
    confidence: confidence,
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

  bool get hasUsableTextGeometry {
    if (!hasTextGeometry ||
        imageWidth <= 0 ||
        imageHeight <= 0 ||
        lines.isEmpty) {
      return false;
    }
    return lines.every(
      (line) =>
          line.text.trim().isNotEmpty &&
          line.left >= 0 &&
          line.top >= 0 &&
          line.width > 0 &&
          line.height > 0 &&
          line.left + line.width <= imageWidth &&
          line.top + line.height <= imageHeight,
    );
  }

  double? get averageWordConfidence {
    final values = lines.map((line) => line.confidence).toList();
    if (values.isEmpty ||
        values.any(
          (value) =>
              value == null || !value.isFinite || value < 0 || value > 100,
        )) {
      return null;
    }
    final scores = values.cast<double>();
    var total = 0.0;
    for (final value in scores) {
      total += value;
    }
    return total / scores.length;
  }

  bool get hasSufficientSearchableConfidence {
    final average = averageWordConfidence;
    if (average == null) return false;
    final containsMath = RegExp(
      r'[=+×÷∑∫√∂∇≤≥±^_]|\b[A-Z][a-z]?\d+[A-Za-z]?\b',
    ).hasMatch(text);
    if (containsMath) {
      return lines.every((line) => line.confidence! >= 90);
    }
    return average >= 80;
  }

  bool get canCreateSearchablePdf =>
      hasUsableTextGeometry && hasSufficientSearchableConfidence;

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
              args: const {
                'psm': '3',
                'preserve_interword_spaces': '1',
                'user_defined_dpi': '300',
              },
            )
          : FlutterTesseractOcr.extractText(
              path,
              language: language,
              args: const {
                'psm': '3',
                'preserve_interword_spaces': '1',
                'user_defined_dpi': '300',
              },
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
    this.enableColumnSegmentation = false,
  });
  final OcrBackend backend;
  final Directory? temporaryDirectory;
  final Duration recognitionTimeout;
  final bool enableColumnSegmentation;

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
    final originalWidth = metadata.width;
    final originalHeight = metadata.height;
    const maxOcrDimension = 2400;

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

    final prepared = await Isolate.run(
      () => _prepareImageForOcr(page.bytes, maxOcrDimension),
    );
    final ocrWidth = prepared.width > 0 ? prepared.width : originalWidth;
    final ocrHeight = prepared.height > 0 ? prepared.height : originalHeight;
    final ocrPadding = prepared.padding;
    final ocrImageBytes = prepared.width > 0 ? prepared.bytes : page.bytes;
    final ocrFilePath =
        '${operationDirectory.path}${Platform.pathSeparator}input_ocr.jpg';
    await File(ocrFilePath).writeAsBytes(ocrImageBytes, flush: true);

    try {
      final hocr = backend.supportsHocr
          ? await _recognizeSafely(
              ocrFilePath,
              language,
              hocr: true,
              isCancelled: isCancelled,
            )
          : '';
      final parsed = _parseHocr(
        hocr,
        page.pageIndex,
        ocrWidth,
        ocrHeight,
        padding: ocrPadding,
      );
      if (parsed.text.trim().isNotEmpty) {
        if (enableColumnSegmentation && backend.supportsHocr) {
          final ocrImage = await Isolate.run(
            () => img.decodeImage(ocrImageBytes),
          );
          if (ocrImage != null) {
            final gutter = _findTwoColumnGutter(ocrImage);
            if (gutter != null && _needsColumnSegmentation(parsed, gutter)) {
              final splitResult = await _recognizeColumns(
                page,
                ocrImage,
                gutter,
                operationDirectory,
                language,
                isCancelled: isCancelled,
              );
              if (splitResult != null) {
                return _scaleResult(splitResult, originalWidth, originalHeight);
              }
            }
          }
        }
        return _scaleResult(parsed, originalWidth, originalHeight);
      }
      if (isCancelled?.call() ?? false) throw const OcrCancelled();

      // Fast fallback: If hOCR returned no text, directly attempt plain text extraction
      final plainText = await _recognizeSafely(
        ocrFilePath,
        language,
        hocr: false,
        isCancelled: isCancelled,
      );
      if (plainText.trim().isNotEmpty) {
        return OcrPageResult(
          pageIndex: page.pageIndex,
          text: plainText.trim(),
          lines: _reflowLines(
            plainText,
            const [],
            originalWidth,
            originalHeight,
          ),
          imageWidth: originalWidth,
          imageHeight: originalHeight,
          hasTextGeometry: false,
        );
      }

      // If even plain text was empty, try illumination normalization retry
      if (backend.supportsHocr) {
        final enhanced = await Isolate.run(
          () => _normalizeUnevenLighting(ocrImageBytes),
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
          enhancedImage?.width ?? ocrWidth,
          enhancedImage?.height ?? ocrHeight,
          padding: ocrPadding,
        );
        if (enhancedResult.text.trim().isNotEmpty) {
          return _scaleResult(enhancedResult, originalWidth, originalHeight);
        }
      }

      return OcrPageResult(
        pageIndex: page.pageIndex,
        text: '',
        lines: const [],
        imageWidth: originalWidth,
        imageHeight: originalHeight,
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

  Future<OcrPageResult?> _recognizeColumns(
    OcrImagePage page,
    img.Image source,
    (int, int) gutter,
    Directory operationDirectory,
    OcrLanguage language, {
    bool Function()? isCancelled,
  }) async {
    final (leftEnd, rightStart) = gutter;
    final leftImage = img.copyCrop(
      source,
      x: 0,
      y: 0,
      width: leftEnd,
      height: source.height,
    );
    final rightImage = img.copyCrop(
      source,
      x: rightStart,
      y: 0,
      width: source.width - rightStart,
      height: source.height,
    );
    final leftPath =
        '${operationDirectory.path}${Platform.pathSeparator}left-column.jpg';
    final rightPath =
        '${operationDirectory.path}${Platform.pathSeparator}right-column.jpg';
    await File(leftPath).writeAsBytes(img.encodeJpg(leftImage, quality: 90), flush: true);
    await File(rightPath).writeAsBytes(img.encodeJpg(rightImage, quality: 90), flush: true);
    final leftHocr = await _recognizeSafely(
      leftPath,
      language,
      hocr: true,
      isCancelled: isCancelled,
    );
    final rightHocr = await _recognizeSafely(
      rightPath,
      language,
      hocr: true,
      isCancelled: isCancelled,
    );
    final left = _parseHocr(
      leftHocr,
      page.pageIndex,
      leftImage.width,
      leftImage.height,
    );
    final right = _parseHocr(
      rightHocr,
      page.pageIndex,
      rightImage.width,
      rightImage.height,
    );
    if (left.text.trim().isEmpty || right.text.trim().isEmpty) return null;
    return OcrPageResult(
      pageIndex: page.pageIndex,
      text: '${left.text.trim()}\n${right.text.trim()}',
      lines: [
        ...left.lines,
        for (final line in right.lines)
          OcrTextLine(
            text: line.text,
            left: line.left + rightStart,
            top: line.top,
            width: line.width,
            height: line.height,
            confidence: line.confidence,
          ),
      ],
      imageWidth: source.width,
      imageHeight: source.height,
      hasTextGeometry:
          left.hasTextGeometry &&
          right.hasTextGeometry &&
          left.lines.isNotEmpty &&
          right.lines.isNotEmpty,
    );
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
            confidence: line.confidence,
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

  static String _sanitizeXml(String input) {
    var sanitized = input.replaceAllMapped(
      RegExp(r'&(?!(?:amp|lt|gt|quot|apos|#\d+|#x[0-9a-fA-F]+);)'),
      (match) => '&amp;',
    );
    sanitized = sanitized.replaceAll(
      RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'),
      '',
    );
    return sanitized;
  }

  OcrPageResult _parseHocr(
    String hocr,
    int pageIndex,
    int imageWidth,
    int imageHeight, {
    int padding = 0,
  }) {
    if (hocr.trim().isEmpty) {
      return OcrPageResult(
        pageIndex: pageIndex,
        text: '',
        lines: const [],
        imageWidth: imageWidth,
        imageHeight: imageHeight,
        hasTextGeometry: false,
      );
    }

    // 1. Try standard XML parsing with sanitization
    try {
      final sanitized = _sanitizeXml(hocr);
      final document = XmlDocument.parse(sanitized);
      final boxes = <OcrTextLine>[];
      final textLines = <String>[];
      for (final element in document.findAllElements('span')) {
        final classes = element.getAttribute('class') ?? '';
        if (!classes.split(RegExp(r'\s+')).contains('ocr_line')) continue;

        final wordElements = element.descendantElements.where((child) {
          final childClasses = child.getAttribute('class') ?? '';
          return childClasses.split(RegExp(r'\s+')).contains('ocrx_word');
        }).toList();

        final lineWords = <String>[];
        var foundWords = false;

        for (final word in wordElements) {
          final wordBox = _parseBox(word.getAttribute('title'), padding);
          final wordText =
              word.innerText.replaceAll(RegExp(r'\s+'), ' ').trim();
          if (wordText.isEmpty) continue;
          lineWords.add(wordText);
          if (wordBox != null) {
            foundWords = true;
            final left = wordBox.$1.clamp(0.0, imageWidth.toDouble());
            final top = wordBox.$2.clamp(0.0, imageHeight.toDouble());
            final width =
                wordBox.$3.clamp(1.0, (imageWidth - left).toDouble());
            final height =
                wordBox.$4.clamp(1.0, (imageHeight - top).toDouble());
            boxes.add(
              OcrTextLine(
                text: wordText,
                left: left,
                top: top,
                width: width,
                height: height,
                confidence: _parseConfidence(word.getAttribute('title')),
              ),
            );
          }
        }

        var lineText = lineWords.isNotEmpty
            ? lineWords.join(' ')
            : element.innerText.replaceAll(RegExp(r'\s+'), ' ').trim();
        lineText = lineText.replaceAllMapped(
          RegExp(r'\s+([,.:;?!])'),
          (match) => match.group(1)!,
        );
        if (lineText.isEmpty) continue;
        textLines.add(lineText);

        if (!foundWords) {
          final lineBox = _parseBox(element.getAttribute('title'), padding);
          if (lineBox != null) {
            final left = lineBox.$1.clamp(0.0, imageWidth.toDouble());
            final top = lineBox.$2.clamp(0.0, imageHeight.toDouble());
            final width =
                lineBox.$3.clamp(1.0, (imageWidth - left).toDouble());
            final height =
                lineBox.$4.clamp(1.0, (imageHeight - top).toDouble());
            boxes.add(
              OcrTextLine(
                text: lineText,
                left: left,
                top: top,
                width: width,
                height: height,
                confidence: _parseConfidence(element.getAttribute('title')),
              ),
            );
          }
        }
      }
      final text = textLines.join('\n');
      if (text.isNotEmpty) {
        final hasGeometry =
            boxes.isNotEmpty &&
            boxes.every(
              (box) =>
                  box.left >= 0 &&
                  box.top >= 0 &&
                  box.width > 0 &&
                  box.height > 0 &&
                  box.left + box.width <= imageWidth &&
                  box.top + box.height <= imageHeight,
            );
        return OcrPageResult(
          pageIndex: pageIndex,
          text: text,
          lines: boxes,
          imageWidth: imageWidth,
          imageHeight: imageHeight,
          hasTextGeometry: hasGeometry,
        );
      }
    } on Object {
      // Fall through to regex extraction
    }

    // 2. Regex fallback for malformed XHTML (unescaped symbols, unclosed tags)
    try {
      final lineRegex = RegExp(
        r'<span[^>]+class=[\x27\x22][^\x27\x22]*\bocr_line\b[^\x27\x22]*[\x27\x22][^>]*title=[\x27\x22]([^\x27\x22]*)[\x27\x22][^>]*>(.*?)</span>',
        dotAll: true,
        caseSensitive: false,
      );
      final wordRegex = RegExp(
        r'<span[^>]+class=[\x27\x22][^\x27\x22]*\bocrx_word\b[^\x27\x22]*[\x27\x22][^>]*title=[\x27\x22]([^\x27\x22]*)[\x27\x22][^>]*>(.*?)</span>',
        dotAll: true,
        caseSensitive: false,
      );
      final tagStrip = RegExp(r'<[^>]+>');

      final boxes = <OcrTextLine>[];
      final textLines = <String>[];

      for (final lineMatch in lineRegex.allMatches(hocr)) {
        final lineTitle = lineMatch.group(1);
        final lineContent = lineMatch.group(2) ?? '';
        final lineWords = <String>[];
        var foundWords = false;

        for (final wordMatch in wordRegex.allMatches(lineContent)) {
          final wordTitle = wordMatch.group(1);
          final rawWordText = wordMatch.group(2) ?? '';
          final wordText = rawWordText
              .replaceAll(tagStrip, ' ')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
          if (wordText.isEmpty) continue;
          lineWords.add(wordText);
          final wordBox = _parseBox(wordTitle, padding);
          if (wordBox != null) {
            foundWords = true;
            final left = wordBox.$1.clamp(0.0, imageWidth.toDouble());
            final top = wordBox.$2.clamp(0.0, imageHeight.toDouble());
            final width =
                wordBox.$3.clamp(1.0, (imageWidth - left).toDouble());
            final height =
                wordBox.$4.clamp(1.0, (imageHeight - top).toDouble());
            boxes.add(
              OcrTextLine(
                text: wordText,
                left: left,
                top: top,
                width: width,
                height: height,
                confidence: _parseConfidence(wordTitle),
              ),
            );
          }
        }

        var lineText = lineWords.isNotEmpty
            ? lineWords.join(' ')
            : lineContent
                .replaceAll(tagStrip, ' ')
                .replaceAll(RegExp(r'\s+'), ' ')
                .trim();
        lineText = lineText.replaceAllMapped(
          RegExp(r'\s+([,.:;?!])'),
          (match) => match.group(1)!,
        );
        if (lineText.isEmpty) continue;
        textLines.add(lineText);

        if (!foundWords) {
          final lineBox = _parseBox(lineTitle, padding);
          if (lineBox != null) {
            final left = lineBox.$1.clamp(0.0, imageWidth.toDouble());
            final top = lineBox.$2.clamp(0.0, imageHeight.toDouble());
            final width =
                lineBox.$3.clamp(1.0, (imageWidth - left).toDouble());
            final height =
                lineBox.$4.clamp(1.0, (imageHeight - top).toDouble());
            boxes.add(
              OcrTextLine(
                text: lineText,
                left: left,
                top: top,
                width: width,
                height: height,
                confidence: _parseConfidence(lineTitle),
              ),
            );
          }
        }
      }

      final text = textLines.join('\n');
      if (text.isNotEmpty) {
        final hasGeometry =
            boxes.isNotEmpty &&
            boxes.every(
              (box) =>
                  box.left >= 0 &&
                  box.top >= 0 &&
                  box.width > 0 &&
                  box.height > 0 &&
                  box.left + box.width <= imageWidth &&
                  box.top + box.height <= imageHeight,
            );
        return OcrPageResult(
          pageIndex: pageIndex,
          text: text,
          lines: boxes,
          imageWidth: imageWidth,
          imageHeight: imageHeight,
          hasTextGeometry: hasGeometry,
        );
      }
    } on Object {
      // Fall through to plain text extraction
    }

    // 3. Fallback: Extract plain text respecting line/block boundaries
    var cleanHtml = hocr
        .replaceAll(RegExp(r'<style[^>]*>.*?</style>', dotAll: true), '')
        .replaceAll(RegExp(r'<script[^>]*>.*?</script>', dotAll: true), '');

    // Insert newlines only at line/block boundaries
    cleanHtml = cleanHtml.replaceAll(
      RegExp(r'</?(?:p|div|br|tr|h\d)\b[^>]*>', caseSensitive: false),
      '\n',
    );
    cleanHtml = cleanHtml.replaceAllMapped(
      RegExp(
        r'<span[^>]+class=[\x27\x22][^\x27\x22]*\bocr_line\b[^\x27\x22]*[\x27\x22][^>]*>(.*?)</span>',
        dotAll: true,
        caseSensitive: false,
      ),
      (match) => '\n${match.group(1)}\n',
    );
    // Replace remaining inline tags (e.g. ocrx_word) with a space
    cleanHtml = cleanHtml.replaceAll(RegExp(r'<[^>]+>'), ' ');
    cleanHtml = cleanHtml
        .replaceAll(RegExp(r'&nbsp;', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'&amp;', caseSensitive: false), '&')
        .replaceAll(RegExp(r'&lt;', caseSensitive: false), '<')
        .replaceAll(RegExp(r'&gt;', caseSensitive: false), '>')
        .replaceAll(RegExp(r'&quot;', caseSensitive: false), '"')
        .replaceAll(RegExp(r'&#39;', caseSensitive: false), "'");

    final plain = cleanHtml
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
        .where((line) => line.isNotEmpty)
        .join('\n')
        .trim();

    return OcrPageResult(
      pageIndex: pageIndex,
      text: plain,
      lines: plain.isNotEmpty
          ? _reflowLines(plain, const [], imageWidth, imageHeight)
          : const [],
      imageWidth: imageWidth,
      imageHeight: imageHeight,
      hasTextGeometry: false,
    );
  }

  (double, double, double, double)? _parseBox(String? title, [int padding = 0]) {
    if (title == null) return null;
    final match = RegExp(
      r'\bbbox\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)',
    ).firstMatch(title);
    if (match == null) return null;
    final values = [for (var i = 1; i <= 4; i++) double.parse(match.group(i)!)];
    return (
      values[0] - padding,
      values[1] - padding,
      values[2] - values[0],
      values[3] - values[1],
    );
  }

  double? _parseConfidence(String? title) {
    if (title == null) return null;
    final match = RegExp(r'\bx_wconf\s+(\d+(?:\.\d+)?)').firstMatch(title);
    return match == null ? null : double.tryParse(match.group(1)!);
  }
}

(int, int)? _findTwoColumnGutter(img.Image image) {
  if (image.width < 700 || image.height < 500) return null;
  final xStep = (image.width ~/ 700).clamp(1, 3);
  final yStep = (image.height ~/ 600).clamp(1, 4);
  final startY = (image.height * .05).round();
  final endY = (image.height * .95).round();
  final rowSamples = (endY - startY) ~/ yStep;
  if (rowSamples < 100) return null;

  final sampledXs = <int>[];
  final darkPerColumn = <int>[];
  for (var x = 0; x < image.width; x += xStep) {
    sampledXs.add(x);
    var dark = 0;
    for (var y = startY; y < endY; y += yStep) {
      if (image.getPixel(x, y).luminance < 205) dark++;
    }
    darkPerColumn.add(dark);
  }

  final quietLimit = (rowSamples * .003).ceil().clamp(1, 3);
  final searchStart = (image.width * .30).round();
  final searchEnd = (image.width * .70).round();
  var bestStart = -1;
  var bestEnd = -1;
  var runStart = -1;
  for (var index = 0; index < sampledXs.length; index++) {
    final x = sampledXs[index];
    final quiet =
        x >= searchStart &&
        x <= searchEnd &&
        darkPerColumn[index] <= quietLimit;
    if (quiet) {
      runStart = runStart < 0 ? index : runStart;
      continue;
    }
    if (runStart >= 0 &&
        (bestStart < 0 ||
            sampledXs[index - 1] - sampledXs[runStart] >
                sampledXs[bestEnd] - sampledXs[bestStart])) {
      bestStart = runStart;
      bestEnd = index - 1;
    }
    runStart = -1;
  }
  if (runStart >= 0 &&
      (bestStart < 0 ||
          sampledXs.last - sampledXs[runStart] >
              sampledXs[bestEnd] - sampledXs[bestStart])) {
    bestStart = runStart;
    bestEnd = sampledXs.length - 1;
  }
  if (bestStart < 0) return null;

  final leftEnd = sampledXs[bestStart];
  final rightStart = sampledXs[bestEnd] + xStep;
  final gapWidth = rightStart - leftEnd;
  if (gapWidth < (image.width * .025).round() ||
      leftEnd < (image.width * .30).round() ||
      rightStart > (image.width * .70).round()) {
    return null;
  }

  var leftInk = 0;
  var rightInk = 0;
  var totalInk = 0;
  for (var index = 0; index < sampledXs.length; index++) {
    final x = sampledXs[index];
    final dark = darkPerColumn[index];
    totalInk += dark;
    if (x >= image.width * .05 && x < leftEnd) leftInk += dark;
    if (x >= rightStart && x < image.width * .95) rightInk += dark;
  }
  final minimumSideInk = (rowSamples * 2).round();
  if (leftInk < minimumSideInk ||
      rightInk < minimumSideInk ||
      (leftInk < rightInk ? leftInk : rightInk) < totalInk * .12) {
    return null;
  }
  return (leftEnd, rightStart);
}

bool _needsColumnSegmentation(OcrPageResult page, (int, int) gutter) {
  final (leftEnd, rightStart) = gutter;
  for (final line in page.lines) {
    if (line.left < leftEnd && (line.left + line.width) > rightStart) {
      return false;
    }
  }
  var sawRight = false;
  var crossedBackToLeft = false;
  for (final line in page.lines) {
    if (line.left + line.width < leftEnd) {
      if (sawRight) crossedBackToLeft = true;
    } else if (line.left > rightStart) {
      sawRight = true;
    }
  }
  return crossedBackToLeft;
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

({Uint8List bytes, int width, int height, int padding}) _prepareImageForOcr(
  Uint8List bytes,
  int maxDimension,
) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    return (bytes: bytes, width: 0, height: 0, padding: 0);
  }

  img.Image working = decoded;
  final maxSide =
      decoded.width > decoded.height ? decoded.width : decoded.height;
  if (maxSide > maxDimension) {
    final scale = maxDimension / maxSide;
    final targetWidth = (decoded.width * scale).round().clamp(1, maxDimension);
    final targetHeight =
        (decoded.height * scale).round().clamp(1, maxDimension);
    working = img.copyResize(
      decoded,
      width: targetWidth,
      height: targetHeight,
      interpolation: img.Interpolation.linear,
    );
  }

  // Add 30px white margin so Tesseract/Leptonica does not clip edge characters.
  final padding = (working.width >= 300 && working.height >= 300) ? 30 : 0;
  final img.Image finalImage;
  if (padding > 0) {
    finalImage = img.Image(
      width: working.width + padding * 2,
      height: working.height + padding * 2,
    );
    finalImage.clear(img.ColorRgb8(255, 255, 255));
    img.compositeImage(finalImage, working, dstX: padding, dstY: padding);
  } else {
    finalImage = working;
  }

  final encoded = Uint8List.fromList(img.encodeJpg(finalImage, quality: 92));
  return (
    bytes: encoded,
    width: working.width,
    height: working.height,
    padding: padding,
  );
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

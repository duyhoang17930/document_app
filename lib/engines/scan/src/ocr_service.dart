import 'dart:io';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tesseract_ocr/flutter_tesseract_ocr.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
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
  });

  final int pageIndex;
  final String text;
  final List<OcrTextLine> lines;
  final int imageWidth;
  final int imageHeight;

  OcrPageResult copyWithText(String value) => OcrPageResult(
    pageIndex: pageIndex,
    text: value,
    lines: _reflowLines(value, lines, imageWidth, imageHeight),
    imageWidth: imageWidth,
    imageHeight: imageHeight,
  );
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

abstract interface class OcrBackend {
  bool get supportsHocr;
  Future<String> recognize(String path, String language, {required bool hocr});
}

class TesseractOcrBackend implements OcrBackend {
  const TesseractOcrBackend();
  @override
  bool get supportsHocr => !Platform.isIOS;
  @override
  Future<String> recognize(String path, String language, {required bool hocr, bool Function()? isCancelled}) {
    // The Android plugin owns one mutable TessBaseAPI shared by both tools.
    final result = _nativeQueue.then((_) {
      if (isCancelled?.call() ?? false) throw const OcrCancelled();
      return hocr
          ? FlutterTesseractOcr.extractHocr(path, language: language, args: const {'psm': '3', 'preserve_interword_spaces': '1'})
          : FlutterTesseractOcr.extractText(path, language: language, args: const {'psm': '3', 'preserve_interword_spaces': '1'});
    });
    _nativeQueue = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }
  static Future<void> _nativeQueue = Future<void>.value();
}

final class OfflineOcrService {
  const OfflineOcrService({this.backend = const TesseractOcrBackend(), this.temporaryDirectory, this.recognitionTimeout = const Duration(minutes: 2)});
  final OcrBackend backend;
  final Directory? temporaryDirectory;
  final Duration recognitionTimeout;

  bool get isSupported => backend is! TesseractOcrBackend || (!kIsWeb && (Platform.isAndroid || Platform.isIOS));

  Future<List<OcrPageResult>> recognizeImages(
    List<OcrImagePage> pages, {
    OcrLanguage language = OcrLanguage.englishVietnamese,
    void Function(int completed, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    if (!isSupported) {
      throw const OcrFailure('Offline OCR is supported on Android and iOS.');
    }
    if (pages.isEmpty) throw const OcrFailure('No pages were selected.');
    final results = <OcrPageResult>[];
    for (var index = 0; index < pages.length; index++) {
      if (isCancelled?.call() ?? false) break;
      results.add(await _recognizePage(pages[index], language));
      onProgress?.call(index + 1, pages.length);
    }
    return results;
  }

  Future<List<OcrImagePage>> rasterizePdf(
    Uint8List bytes, {
    int? maxPages,
    String password = '',
    void Function(int completed, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    if (!isSupported) {
      throw const OcrFailure('Offline OCR is supported on Android and iOS.');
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
      final count = document.pages.length;
      for (var index = 0; index < count; index++) {
        if (isCancelled?.call() ?? false) throw const OcrCancelled();
        final page = document.pages[index];
        final width = (page.width * 2).round().clamp(1, 2400);
        final height = (page.height * 2).round().clamp(1, 2400);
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
          pages.add(
            OcrImagePage(
              bytes: Uint8List.fromList(img.encodePng(image)),
              name: 'page-${index + 1}.png',
              pageIndex: index,
            ),
          );
        } finally {
          rendered.dispose();
        }
        onProgress?.call(index + 1, count);
      }
      return pages;
    } finally {
      await document.dispose();
    }
  }

  Future<OcrPageResult> _recognizePage(
    OcrImagePage page,
    OcrLanguage language,
  ) async {
    final temp = temporaryDirectory ?? await getTemporaryDirectory();
    final file = File(
      '${temp.path}${Platform.pathSeparator}'
      'document-app-ocr-${DateTime.now().microsecondsSinceEpoch}.png',
    );
    await file.writeAsBytes(page.bytes, flush: true);
    try {
      final decoded = img.decodeImage(page.bytes);
      if (decoded == null) {
        throw const OcrFailure('The image could not be decoded.');
      }
      final hocr = backend.supportsHocr ? await backend.recognize(file.path, language.tesseractCode, hocr: true).timeout(recognitionTimeout) : '';
      final parsed = _parseHocr(
        hocr,
        page.pageIndex,
        decoded.width,
        decoded.height,
      );
      if (parsed.text.trim().isNotEmpty) return parsed;
      final text = await backend.recognize(file.path, language.tesseractCode, hocr: false).timeout(recognitionTimeout);
      return OcrPageResult(
        pageIndex: page.pageIndex,
        text: text.trim(),
        lines: _reflowLines(text, const [], decoded.width, decoded.height),
        imageWidth: decoded.width,
        imageHeight: decoded.height,
      );
    } on OcrFailure {
      rethrow;
    } on Object catch (error) {
      throw OcrFailure('OCR failed for ${page.name}: $error');
    } finally {
      try {
        if (await file.exists()) await file.delete();
      } on Object {
        // Temporary OCR input cleanup is best-effort.
      }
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
      final lines = <OcrTextLine>[];
      for (final element in document.findAllElements('span')) {
        final classes = element.getAttribute('class') ?? '';
        if (!classes.split(RegExp(r'\s+')).contains('ocr_line')) continue;
        final box = _parseBox(element.getAttribute('title'));
        final text = element.innerText.trim();
        if (box == null || text.isEmpty) continue;
        lines.add(
          OcrTextLine(
            text: text,
            left: box.$1,
            top: box.$2,
            width: box.$3,
            height: box.$4,
          ),
        );
      }
      final text = lines.map((line) => line.text).join('\n');
      return OcrPageResult(
        pageIndex: pageIndex,
        text: text,
        lines: lines,
        imageWidth: imageWidth,
        imageHeight: imageHeight,
      );
    } on Object {
      return const OcrPageResult(
        pageIndex: 0,
        text: '',
        lines: [],
        imageWidth: 1,
        imageHeight: 1,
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

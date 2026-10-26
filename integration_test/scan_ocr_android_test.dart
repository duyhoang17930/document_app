import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:document_app/engines/scan/engine_scan.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tesseract_ocr/flutter_tesseract_ocr.dart';
import 'package:image/image.dart' as raster;
import 'package:integration_test/integration_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_document/pdf_document.dart' as parsed_pdf;
import 'package:pdfrx/pdfrx.dart' as pdfrx;

const _benchmarkLabel = String.fromEnvironment(
  'OCR_BENCHMARK_LABEL',
  defaultValue: 'current',
);

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('English-first OCR quality and searchable PDF benchmark', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('OCR benchmark'))),
    );
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      final root = await Directory.systemTemp.createTemp('scan-ocr-benchmark-');
      addTearDown(() async {
        if (await root.exists()) await root.delete(recursive: true);
      });
      final corpus = await _buildCorpus();
      final english = corpus
          .where((fixture) => fixture.language == OcrLanguage.english)
          .toList();
      final vietnamese = corpus
          .where((fixture) => fixture.language != OcrLanguage.english)
          .toList();

      final baselineService = OfflineOcrService(temporaryDirectory: root);
      final englishBaseline = await _measure(
        'english-psm3-unsegmented-baseline',
        OfflineOcrService(
          temporaryDirectory: root,
          enableColumnSegmentation: false,
        ),
        english,
        language: OcrLanguage.english,
      );
      final productionDefault = await _measure(
        'production-default',
        baselineService,
        corpus,
      );
      final englishOnly = await _measure(
        'english-psm3',
        baselineService,
        english,
        language: OcrLanguage.english,
      );
      final vietnameseOnly = await _measure(
        'vietnamese-psm3',
        baselineService,
        vietnamese,
        language: OcrLanguage.vietnamese,
      );
      final pageScaleMetrics = await _measurePageScales(root, english.first);
      final cancellationMetrics = await _measureCancellation(
        root,
        english.first,
      );

      final layoutSubset = english
          .where(
            (fixture) => const {
              'small-text',
              'invoice',
              'receipt',
              'two-column',
              'scientific-two-column',
              'low-light',
              'skewed',
            }.contains(fixture.name),
          )
          .toList();
      final psm4 = await _measure(
        'english-psm4',
        OfflineOcrService(
          backend: const _ConfigurableTesseractBackend(psm: 4),
          temporaryDirectory: root,
          enableColumnSegmentation: false,
        ),
        layoutSubset,
        language: OcrLanguage.english,
      );
      final psm6 = await _measure(
        'english-psm6',
        OfflineOcrService(
          backend: const _ConfigurableTesseractBackend(psm: 6),
          temporaryDirectory: root,
          enableColumnSegmentation: false,
        ),
        layoutSubset,
        language: OcrLanguage.english,
      );

      final dpiMetrics = await _measureDpi(root);
      final multiPagePdf = await _measureMultiPageScannedPdf(root, english);
      final bornDigitalPdf = await _measureBornDigitalPdf(root);
      final searchableMetrics = await _searchablePdfMetrics(
        root,
        english.first,
        englishOnly.results.first,
      );

      final concurrent = await Future.wait([
        OfflineOcrService(
          temporaryDirectory: root,
        ).recognizeImages([english.first.page], language: OcrLanguage.english),
        OfflineOcrService(
          temporaryDirectory: root,
        ).recognizeImages([english[1].page], language: OcrLanguage.english),
      ]);
      expect(concurrent.expand((result) => result), hasLength(2));
      expect(
        concurrent
            .expand((result) => result)
            .every((result) => result.text.trim().isNotEmpty),
        isTrue,
      );
      expect(productionDefault.results, hasLength(corpus.length));
      expect(englishOnly.results, hasLength(english.length));
      expect(vietnameseOnly.results, hasLength(vietnamese.length));
      expect(
        englishOnly
            .results[english.indexWhere(
              (fixture) => fixture.name == 'formula-heavy',
            )]
            .canCreateSearchablePdf,
        isFalse,
      );
      expect(
        englishOnly
            .results[english.indexWhere(
              (fixture) => fixture.name == 'scientific-two-column',
            )]
            .canCreateSearchablePdf,
        isFalse,
      );
      expect(cancellationMetrics['cancelled'], isTrue);
      expect(cancellationMetrics['temporaryEntriesAfter'], 0);
      expect(searchableMetrics['pageCount'], 1);
      expect(searchableMetrics['hasImage'], isTrue);
      expect(searchableMetrics['hasText'], isTrue);

      binding.reportData = {
        'label': _benchmarkLabel,
        'environment': {
          'platform': Platform.operatingSystem,
          'corpusPages': corpus.length,
          'englishPages': english.length,
          'vietnameseOrMixedPages': vietnamese.length,
          'engModelBytes': (await rootBundle.load(
            'assets/tessdata/eng.traineddata',
          )).lengthInBytes,
          'vieModelBytes': (await rootBundle.load(
            'assets/tessdata/vie.traineddata',
          )).lengthInBytes,
        },
        'productionDefault': productionDefault.metrics,
        'englishPsm3UnsegmentedBaseline': englishBaseline.metrics,
        'englishPsm3': englishOnly.metrics,
        'vietnamesePsm3': vietnameseOnly.metrics,
        'pageScaleBatches': pageScaleMetrics,
        'cancellation': cancellationMetrics,
        'englishPsm4Subset': psm4.metrics,
        'englishPsm6Subset': psm6.metrics,
        'dpi': dpiMetrics,
        'multiPageScannedPdf': multiPagePdf,
        'bornDigitalPdf': bornDigitalPdf,
        'searchablePdf': searchableMetrics,
        'fixtureGroundTruth': {
          for (final fixture in corpus) fixture.name: fixture.groundTruth,
        },
        'note':
            'Single Android profile run; CER/WER preserve punctuation and '
            'Unicode, collapse whitespace, and do not strip diacritics.',
      };
    });
  });
}

final class _ConfigurableTesseractBackend implements OcrBackend {
  const _ConfigurableTesseractBackend({required this.psm});

  final int psm;

  @override
  bool get supportsHocr => true;

  @override
  Future<String> recognize(
    String path,
    String language, {
    required bool hocr,
    bool Function()? isCancelled,
  }) {
    final args = {'psm': '$psm', 'preserve_interword_spaces': '1'};
    return hocr
        ? FlutterTesseractOcr.extractHocr(path, language: language, args: args)
        : FlutterTesseractOcr.extractText(path, language: language, args: args);
  }
}

final class _Fixture {
  const _Fixture({
    required this.name,
    required this.groundTruth,
    required this.page,
    required this.language,
  });

  final String name;
  final String groundTruth;
  final OcrImagePage page;
  final OcrLanguage language;
}

final class _Measurement {
  const _Measurement(this.results, this.metrics);

  final List<OcrPageResult> results;
  final Map<String, Object> metrics;
}

Future<_Measurement> _measure(
  String name,
  OfflineOcrService service,
  List<_Fixture> fixtures, {
  OcrLanguage? language,
}) async {
  final watch = Stopwatch()..start();
  final beforeRss = ProcessInfo.currentRss;
  var sampledPeakRss = beforeRss;
  final rssSampler = Timer.periodic(const Duration(milliseconds: 50), (_) {
    sampledPeakRss = math.max(sampledPeakRss, ProcessInfo.currentRss);
  });
  final pages = [for (final fixture in fixtures) fixture.page];
  late final List<OcrPageResult> results;
  try {
    results = language == null
        ? await service.recognizeImages(pages)
        : await service.recognizeImages(pages, language: language);
  } finally {
    rssSampler.cancel();
    sampledPeakRss = math.max(sampledPeakRss, ProcessInfo.currentRss);
  }
  final elapsed = watch.elapsedMilliseconds;
  var charEdits = 0;
  var charCount = 0;
  var wordEdits = 0;
  var wordCount = 0;
  var punctuationExpected = 0;
  var punctuationMatched = 0;
  var digitExpected = 0;
  var digitMatched = 0;
  final samples = <Map<String, Object>>[];
  for (var index = 0; index < fixtures.length; index++) {
    final expected = _normalize(fixtures[index].groundTruth);
    final actual = _normalize(results[index].text);
    final expectedChars = expected.runes.toList();
    final actualChars = actual.runes.toList();
    final expectedWords = expected.split(' ');
    final actualWords = actual.isEmpty ? <String>[] : actual.split(' ');
    final chars = _distance(expectedChars, actualChars);
    final words = _distance(expectedWords, actualWords);
    charEdits += chars;
    charCount += expectedChars.length;
    wordEdits += words;
    wordCount += expectedWords.length;
    final punctuation = RegExp(r'''[.,:;!?$€£%&@#'"()/-]''');
    for (final match in punctuation.allMatches(expected)) {
      punctuationExpected++;
      if (actual.contains(match.group(0)!)) punctuationMatched++;
    }
    for (final match in RegExp(r'[0-9]').allMatches(expected)) {
      digitExpected++;
      if (actual.contains(match.group(0)!)) digitMatched++;
    }
    samples.add({
      'name': fixtures[index].name,
      'cer': expectedChars.isEmpty ? 0 : chars / expectedChars.length,
      'wer': expectedWords.isEmpty ? 0 : words / expectedWords.length,
      'recognizedCharacters': actualChars.length,
      'lineCount': results[index].lines.length,
      'meanWordConfidence': results[index].averageWordConfidence ?? -1,
      'canCreateSearchablePdf': results[index].canCreateSearchablePdf,
      'recognizedText': results[index].text,
      'boxes': [
        for (final line in results[index].lines)
          {
            'text': line.text,
            'left': line.left,
            'top': line.top,
            'width': line.width,
            'height': line.height,
          },
      ],
      'boxesWithinImage': results[index].lines.every(
        (line) =>
            line.left >= 0 &&
            line.top >= 0 &&
            line.width > 0 &&
            line.height > 0 &&
            line.left + line.width <= results[index].imageWidth &&
            line.top + line.height <= results[index].imageHeight,
      ),
    });
  }
  return _Measurement(results, {
    'name': name,
    'language': language?.tesseractCode ?? 'default',
    'pages': fixtures.length,
    'elapsedMs': elapsed,
    'millisecondsPerPage': elapsed / fixtures.length,
    'rssDelta': ProcessInfo.currentRss - beforeRss,
    'sampledPeakRss': sampledPeakRss,
    'sampledPeakRssDelta': sampledPeakRss - beforeRss,
    'cer': charCount == 0 ? 0 : charEdits / charCount,
    'wer': wordCount == 0 ? 0 : wordEdits / wordCount,
    'punctuationRecall': punctuationExpected == 0
        ? 1
        : punctuationMatched / punctuationExpected,
    'digitRecall': digitExpected == 0 ? 1 : digitMatched / digitExpected,
    'samples': samples,
  });
}

Future<List<Map<String, Object>>> _measurePageScales(
  Directory root,
  _Fixture fixture,
) async {
  final measurements = <Map<String, Object>>[];
  for (final count in [10, 30, 50]) {
    final pages = [
      for (var index = 0; index < count; index++)
        OcrImagePage(
          bytes: fixture.page.bytes,
          name: 'batch-$count-page-${index + 1}.png',
          pageIndex: index,
        ),
    ];
    final beforeRss = ProcessInfo.currentRss;
    var sampledPeakRss = beforeRss;
    final sampler = Timer.periodic(const Duration(milliseconds: 50), (_) {
      sampledPeakRss = math.max(sampledPeakRss, ProcessInfo.currentRss);
    });
    final watch = Stopwatch()..start();
    late final List<OcrPageResult> results;
    try {
      results = await OfflineOcrService(
        temporaryDirectory: root,
      ).recognizeImages(pages, language: OcrLanguage.english);
    } finally {
      sampler.cancel();
      sampledPeakRss = math.max(sampledPeakRss, ProcessInfo.currentRss);
    }
    watch.stop();
    final remainingTemporaryEntries = await root.list().length;
    measurements.add({
      'pages': count,
      'completedPages': results.length,
      'elapsedMs': watch.elapsedMilliseconds,
      'millisecondsPerPage': watch.elapsedMilliseconds / count,
      'sampledPeakRss': sampledPeakRss,
      'sampledPeakRssDelta': sampledPeakRss - beforeRss,
      'temporaryEntriesAfter': remainingTemporaryEntries,
    });
  }
  return measurements;
}

Future<Map<String, Object>> _measureCancellation(
  Directory root,
  _Fixture fixture,
) async {
  var requestCancellation = false;
  var cancelled = false;
  try {
    await OfflineOcrService(temporaryDirectory: root).recognizeImages(
      [
        for (var index = 0; index < 3; index++)
          OcrImagePage(
            bytes: fixture.page.bytes,
            name: 'cancel-page-${index + 1}.png',
            pageIndex: index,
          ),
      ],
      language: OcrLanguage.english,
      isCancelled: () => requestCancellation,
      onProgress: (completed, _) {
        if (completed == 1) requestCancellation = true;
      },
    );
  } on OcrCancelled {
    cancelled = true;
  }
  return {
    'cancelled': cancelled,
    'temporaryEntriesAfter': await root.list().length,
  };
}

Future<List<Map<String, Object>>> _measureDpi(Directory root) async {
  final fontBytes = (await rootBundle.load(
    'assets/fonts/NotoSans-Regular.ttf',
  )).buffer.asUint8List();
  final font = pw.Font.ttf(ByteData.sublistView(fontBytes));
  const truth = 'Small print at 8 pt: Invoice total USD 1,234.56.';
  final source = pw.Document()
    ..addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) =>
            pw.Text(truth, style: pw.TextStyle(font: font, fontSize: 8)),
      ),
    );
  final bytes = await source.save();
  final outputs = <Map<String, Object>>[];
  for (final dpi in [150, 200, 300]) {
    final page = await _rasterizeAtDpi(bytes, dpi);
    final result = await OfflineOcrService(
      temporaryDirectory: root,
    ).recognizeImages([page], language: OcrLanguage.english);
    final actual = _normalize(result.single.text);
    final expected = _normalize(truth);
    outputs.add({
      'dpi': dpi,
      'width': raster.decodePng(page.bytes)!.width,
      'height': raster.decodePng(page.bytes)!.height,
      'cer':
          _distance(expected.runes.toList(), actual.runes.toList()) /
          expected.runes.length,
      'wer':
          _distance(expected.split(' '), actual.split(' ')) /
          expected.split(' ').length,
    });
  }
  return outputs;
}

Future<Map<String, Object>> _measureMultiPageScannedPdf(
  Directory root,
  List<_Fixture> english,
) async {
  final source = pw.Document();
  for (final fixture in english.take(3)) {
    final decoded = raster.decodeImage(fixture.page.bytes)!;
    source.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(
          decoded.width.toDouble(),
          decoded.height.toDouble(),
          marginAll: 0,
        ),
        build: (_) =>
            pw.Image(pw.MemoryImage(fixture.page.bytes), fit: pw.BoxFit.fill),
      ),
    );
  }
  final sourceBytes = await source.save();
  final service = OfflineOcrService(temporaryDirectory: root);
  final watch = Stopwatch()..start();
  final pages = await service.rasterizePdf(sourceBytes);
  final results = await service.recognizeImages(
    pages,
    language: OcrLanguage.english,
  );
  watch.stop();
  var edits = 0;
  var characters = 0;
  for (var index = 0; index < results.length; index++) {
    final expected = _normalize(english[index].groundTruth).runes.toList();
    final actual = _normalize(results[index].text).runes.toList();
    edits += _distance(expected, actual);
    characters += expected.length;
  }
  return {
    'pages': pages.length,
    'elapsedMs': watch.elapsedMilliseconds,
    'cer': edits / characters,
    'pageOrder': [for (final page in pages) page.pageIndex],
  };
}

Future<Map<String, Object>> _measureBornDigitalPdf(Directory root) async {
  final font = pw.Font.ttf(
    (await rootBundle.load(
      'assets/fonts/NotoSans-Regular.ttf',
    )).buffer.asByteData(),
  );
  const truth = 'Born-digital invoice 2048 remains vector text.';
  final source = pw.Document()
    ..addPage(
      pw.Page(
        build: (_) => pw.Column(
          children: [
            pw.Text(truth, style: pw.TextStyle(font: font)),
            pw.Container(
              width: 120,
              height: 20,
              decoration: pw.BoxDecoration(border: pw.Border.all()),
            ),
          ],
        ),
      ),
    );
  final bytes = Uint8List.fromList(await source.save());
  final snapshot = Uint8List.fromList(bytes);
  final extracted = await OfflineOcrService(
    temporaryDirectory: root,
  ).extractEmbeddedPdfText(bytes);
  return {
    'pages': extracted?.pages.length ?? 0,
    'text': extracted?.pages.map((page) => page.text).join(' ') ?? '',
    'sourceUnchanged': _bytesEqual(bytes, snapshot),
    'rasterizedPages': 0,
  };
}

Future<OcrImagePage> _rasterizeAtDpi(Uint8List bytes, int dpi) async {
  final document = await pdfrx.PdfDocument.openData(bytes);
  try {
    final page = document.pages.first;
    final scale = dpi / 72;
    final rendered = await page.render(
      fullWidth: page.width * scale,
      fullHeight: page.height * scale,
    );
    if (rendered == null) throw StateError('Could not render benchmark PDF.');
    try {
      final image = raster.Image.fromBytes(
        width: rendered.width,
        height: rendered.height,
        bytes: rendered.pixels.buffer,
        numChannels: 4,
        order: raster.ChannelOrder.bgra,
      );
      return OcrImagePage(
        bytes: Uint8List.fromList(raster.encodePng(image)),
        name: 'dpi-$dpi.png',
        pageIndex: 0,
      );
    } finally {
      rendered.dispose();
    }
  } finally {
    await document.dispose();
  }
}

Future<Map<String, Object>> _searchablePdfMetrics(
  Directory root,
  _Fixture fixture,
  OcrPageResult result,
) async {
  final font = (await rootBundle.load(
    'assets/fonts/NotoSans-Regular.ttf',
  )).buffer.asUint8List();
  final output = await const SearchablePdfService().build([
    SearchablePdfPage(image: fixture.page.bytes, ocr: result),
  ], fontBytes: font);
  final savedFile = File('${root.path}${Platform.pathSeparator}searchable.pdf');
  await savedFile.writeAsBytes(output, flush: true);
  final reopened = await savedFile.readAsBytes();
  final document = parsed_pdf.PdfDocument.open(reopened);
  final elements = parsed_pdf.PdfPageElements.of(document, 0).elements;
  final extracted = elements
      .where((element) => element.kind == parsed_pdf.PdfElementKind.text)
      .map((element) => element.text ?? '')
      .join(' ');
  final pageWidth = 595.0;
  final scale = pageWidth / result.imageWidth;
  final pageHeight = result.imageHeight * scale;
  final textElements = elements
      .where(
        (element) =>
            element.kind == parsed_pdf.PdfElementKind.text &&
            element.bounds != null,
      )
      .toList();
  final aligned = textElements.where((element) {
    final bounds = element.bounds!;
    final centerX = (bounds.left + bounds.right) / 2;
    final centerY = (bounds.bottom + bounds.top) / 2;
    return result.lines.any((line) {
      final left = line.left * scale;
      final right = (line.left + line.width) * scale;
      final bottom = pageHeight - (line.top + line.height) * scale;
      final top = pageHeight - line.top * scale;
      return centerX >= left - 2 &&
          centerX <= right + 2 &&
          centerY >= bottom - 2 &&
          centerY <= top + 2;
    });
  }).length;
  return {
    'pageCount': document.pageCount,
    'outputBytes': output.length,
    'savedAndReopened': reopened.length == output.length,
    'hasImage': elements.any(
      (element) => element.kind == parsed_pdf.PdfElementKind.image,
    ),
    'hasText': extracted.trim().isNotEmpty,
    'textCer':
        _distance(
          _normalize(fixture.groundTruth).runes.toList(),
          _normalize(extracted).runes.toList(),
        ) /
        _normalize(fixture.groundTruth).runes.length,
    'extractedText': _normalize(extracted),
    'textElements': elements
        .where((element) => element.kind == parsed_pdf.PdfElementKind.text)
        .length,
    'lineBoxAlignment': textElements.isEmpty
        ? 0
        : aligned / textElements.length,
  };
}

bool _bytesEqual(Uint8List first, Uint8List second) {
  if (first.length != second.length) return false;
  for (var index = 0; index < first.length; index++) {
    if (first[index] != second[index]) return false;
  }
  return true;
}

Future<List<_Fixture>> _buildCorpus() async {
  final specs =
      <
        ({
          String name,
          List<String> left,
          List<String> right,
          double size,
          Color background,
          Color foreground,
          double rotation,
          bool shadow,
          bool blur,
          OcrLanguage language,
        })
      >[
        (
          name: 'printed-document',
          left: [
            'DOCUMENT PROCESSING REPORT',
            'The quick brown fox jumps over the lazy dog.',
            'Accuracy, privacy, and speed matter.',
          ],
          right: const [],
          size: 48,
          background: Colors.white,
          foreground: Colors.black,
          rotation: 0,
          shadow: false,
          blur: false,
          language: OcrLanguage.english,
        ),
        (
          name: 'small-text',
          left: [
            'SMALL PRINT SAMPLE',
            'This paragraph simulates compact 8 pt business text.',
            'Reference ID: DOC-2026-1048.',
          ],
          right: const [],
          size: 24,
          background: Colors.white,
          foreground: Colors.black,
          rotation: 0,
          shadow: false,
          blur: false,
          language: OcrLanguage.english,
        ),
        (
          name: 'business-letter',
          left: [
            'October 26, 2026',
            'Dear Customer,',
            'Thank you for choosing DocumentApp.',
            'Sincerely,',
            'Operations Team',
          ],
          right: const [],
          size: 44,
          background: Colors.white,
          foreground: Colors.black,
          rotation: 0,
          shadow: false,
          blur: false,
          language: OcrLanguage.english,
        ),
        (
          name: 'invoice',
          left: [
            'INVOICE #A-2048',
            'Item Quantity Price',
            'Paper 12 USD 24.00',
            'Tax 8% USD 1.92',
            'TOTAL USD 25.92',
          ],
          right: const [],
          size: 42,
          background: Colors.white,
          foreground: Colors.black,
          rotation: 0,
          shadow: false,
          blur: false,
          language: OcrLanguage.english,
        ),
        (
          name: 'receipt',
          left: [
            'CITY MARKET',
            'Coffee x1 \$4.50',
            'Sandwich x2 \$12.00',
            'TOTAL \$16.50',
            'Thank you!',
          ],
          right: const [],
          size: 40,
          background: Colors.white,
          foreground: Colors.black,
          rotation: 0,
          shadow: false,
          blur: false,
          language: OcrLanguage.english,
        ),
        (
          name: 'table',
          left: [
            'QUARTERLY TABLE',
            'Region Q1 Q2 Q3',
            'North 120 135 142',
            'South 98 104 111',
          ],
          right: const [],
          size: 42,
          background: Colors.white,
          foreground: Colors.black,
          rotation: 0,
          shadow: false,
          blur: false,
          language: OcrLanguage.english,
        ),
        (
          name: 'two-column',
          left: ['LEFT COLUMN', 'Alpha project summary.', 'Budget approved.'],
          right: ['RIGHT COLUMN', 'Beta project update.', 'Launch scheduled.'],
          size: 38,
          background: Colors.white,
          foreground: Colors.black,
          rotation: 0,
          shadow: false,
          blur: false,
          language: OcrLanguage.english,
        ),
        (
          name: 'scientific-two-column',
          left: [
            'ABSTRACT',
            'We study du/dt = D\u2207\u00b2u.',
            'As t \u2192 \u221e, u(x,t) converges.',
            'Greek symbols: \u03b1 + \u03b2 = \u03b3.',
          ],
          right: [
            'RESULTS',
            'Mean error was 2.4 \u00d7 10\u207b\u00b3 (n = 12).',
            'Equation 1: E = mc\u00b2 / 2.',
          ],
          size: 36,
          background: Colors.white,
          foreground: Colors.black,
          rotation: 0,
          shadow: false,
          blur: false,
          language: OcrLanguage.english,
        ),
        (
          name: 'formula-heavy',
          left: [
            'FORMULA PAGE',
            'H\u2082O + CO\u2082 \u21cc H\u2082CO\u2083',
            '\u222b\u2080\u00b9 x\u00b2 dx = \u2153',
            'F = ma; a = \u0394v / \u0394t',
            'CH\u2084 + 2O\u2082 \u2192 CO\u2082 + 2H\u2082O',
          ],
          right: const [],
          size: 38,
          background: Colors.white,
          foreground: Colors.black,
          rotation: 0,
          shadow: false,
          blur: false,
          language: OcrLanguage.english,
        ),
        (
          name: 'landscape',
          left: [
            'LANDSCAPE DOCUMENT',
            'The page keeps its natural reading direction.',
            'Horizontal scans should preserve all content.',
          ],
          right: const [],
          size: 42,
          background: Colors.white,
          foreground: Colors.black,
          rotation: 0,
          shadow: false,
          blur: false,
          language: OcrLanguage.english,
        ),
        (
          name: 'synthetic-camera-like',
          left: [
            'CAMERA STYLE DOCUMENT',
            'Perspective capture can introduce skew and shade.',
            'Keep source pixels when OCR is uncertain.',
          ],
          right: const [],
          size: 42,
          background: Color(0xffeeeae2),
          foreground: Color(0xff302f2c),
          rotation: 2,
          shadow: true,
          blur: true,
          language: OcrLanguage.english,
        ),
        (
          name: 'symbols-currency',
          left: [
            'ACCOUNT SUMMARY',
            'USD \$1,234.56',
            'EUR €789.10',
            'Discount 15% & fee #42',
          ],
          right: const [],
          size: 44,
          background: Colors.white,
          foreground: Colors.black,
          rotation: 0,
          shadow: false,
          blur: false,
          language: OcrLanguage.english,
        ),
        (
          name: 'low-light',
          left: [
            'LOW LIGHT DOCUMENT',
            'Contract number L-9087.',
            'Payment due in 30 days.',
          ],
          right: const [],
          size: 46,
          background: Color(0xff9a948a),
          foreground: Color(0xff292724),
          rotation: 0,
          shadow: false,
          blur: false,
          language: OcrLanguage.english,
        ),
        (
          name: 'skewed',
          left: [
            'SKEWED CAMERA PAGE',
            'Text lines should remain readable.',
            'Angle approximately three degrees.',
          ],
          right: const [],
          size: 44,
          background: Colors.white,
          foreground: Colors.black,
          rotation: 3,
          shadow: false,
          blur: false,
          language: OcrLanguage.english,
        ),
        (
          name: 'shadowed',
          left: [
            'SHADOWED DOCUMENT',
            'Important terms and conditions apply.',
            'Keep punctuation: yes, no, maybe.',
          ],
          right: const [],
          size: 44,
          background: Colors.white,
          foreground: Colors.black,
          rotation: 0,
          shadow: true,
          blur: false,
          language: OcrLanguage.english,
        ),
        (
          name: 'blurred',
          left: [
            'BLURRED CAMERA IMAGE',
            'Meeting starts at 09:30 AM.',
            'Room B-12, second floor.',
          ],
          right: const [],
          size: 44,
          background: Colors.white,
          foreground: Colors.black,
          rotation: 0,
          shadow: false,
          blur: true,
          language: OcrLanguage.english,
        ),
        (
          name: 'mixed-case-punctuation',
          left: [
            "Dr. Smith's e-mail: Test.User@example.com",
            'Version v2.5 (beta) — ready?',
            'IDs: O0-Il-2026.',
          ],
          right: const [],
          size: 40,
          background: Colors.white,
          foreground: Colors.black,
          rotation: 0,
          shadow: false,
          blur: false,
          language: OcrLanguage.english,
        ),
        (
          name: 'vietnamese-diacritics',
          left: [
            'TÀI LIỆU TIẾNG VIỆT',
            'Cộng hòa xã hội chủ nghĩa Việt Nam.',
            'Độc lập, tự do và hạnh phúc.',
          ],
          right: const [],
          size: 44,
          background: Colors.white,
          foreground: Colors.black,
          rotation: 0,
          shadow: false,
          blur: false,
          language: OcrLanguage.vietnamese,
        ),
        (
          name: 'english-vietnamese-mixed',
          left: [
            'BILINGUAL NOTICE',
            'Meeting schedule: Monday at 9 AM.',
            'Lịch họp: Thứ Hai lúc 9 giờ sáng.',
          ],
          right: const [],
          size: 42,
          background: Colors.white,
          foreground: Colors.black,
          rotation: 0,
          shadow: false,
          blur: false,
          language: OcrLanguage.englishVietnamese,
        ),
      ];

  final fixtures = <_Fixture>[];
  for (var index = 0; index < specs.length; index++) {
    final spec = specs[index];
    final bytes = await _renderFixture(
      left: spec.left,
      right: spec.right,
      fontSize: spec.size,
      background: spec.background,
      foreground: spec.foreground,
      rotationDegrees: spec.rotation,
      shadow: spec.shadow,
      blur: spec.blur,
      landscape: spec.name == 'landscape',
    );
    final truth = [...spec.left, ...spec.right].join('\n');
    fixtures.add(
      _Fixture(
        name: spec.name,
        groundTruth: truth,
        page: OcrImagePage(
          bytes: bytes,
          name: '${spec.name}.png',
          pageIndex: index,
        ),
        language: spec.language,
      ),
    );
  }
  return fixtures;
}

Future<Uint8List> _renderFixture({
  required List<String> left,
  required List<String> right,
  required double fontSize,
  required Color background,
  required Color foreground,
  required double rotationDegrees,
  required bool shadow,
  required bool blur,
  bool landscape = false,
}) async {
  final width = landscape ? 1800 : 1400;
  final height = landscape ? 1400 : 1800;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = background,
  );
  canvas.save();
  if (rotationDegrees != 0) {
    canvas
      ..translate(width / 2, height / 2)
      ..rotate(rotationDegrees * math.pi / 180)
      ..translate(-width / 2, -height / 2);
  }
  _paintLines(canvas, left, 100, 140, 560, fontSize, foreground);
  if (right.isNotEmpty) {
    _paintLines(canvas, right, 760, 140, 540, fontSize, foreground);
  }
  canvas.restore();
  if (shadow) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 0),
          Offset(width.toDouble(), height.toDouble()),
          const [Color(0x99000000), Color(0x00000000), Color(0x55000000)],
          const [0, .55, 1],
        ),
    );
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  if (data == null) throw StateError('Could not encode OCR fixture.');
  var bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  if (blur) {
    final decoded = raster.decodePng(bytes)!;
    bytes = Uint8List.fromList(
      raster.encodePng(raster.gaussianBlur(decoded, radius: 2)),
    );
  }
  return Uint8List.fromList(bytes);
}

void _paintLines(
  Canvas canvas,
  List<String> lines,
  double x,
  double y,
  double maxWidth,
  double fontSize,
  Color color,
) {
  var top = y;
  for (final line in lines) {
    final painter = TextPainter(
      text: TextSpan(
        text: line,
        style: TextStyle(
          color: color,
          fontFamily: 'NotoSans',
          fontSize: fontSize,
          height: 1.25,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);
    painter.paint(canvas, Offset(x, top));
    top += painter.height + fontSize * .65;
  }
}

String _normalize(String value) =>
    value.replaceAll('\r\n', '\n').replaceAll(RegExp(r'\s+'), ' ').trim();

int _distance<T>(List<T> first, List<T> second) {
  var previous = List<int>.generate(second.length + 1, (index) => index);
  for (var row = 1; row <= first.length; row++) {
    final current = List<int>.filled(second.length + 1, 0)..[0] = row;
    for (var column = 1; column <= second.length; column++) {
      current[column] = math.min(
        math.min(current[column - 1] + 1, previous[column] + 1),
        previous[column - 1] + (first[row - 1] == second[column - 1] ? 0 : 1),
      );
    }
    previous = current;
  }
  return previous.last;
}

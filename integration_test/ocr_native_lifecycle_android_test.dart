import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:document_app/engines/scan/engine_scan.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tesseract_ocr/flutter_tesseract_ocr.dart';
import 'package:integration_test/integration_test.dart';

const _label = String.fromEnvironment(
  'OCR_RUN_LABEL',
  defaultValue: 'task_05_13b_after',
);
const _switches = int.fromEnvironment('OCR_SWITCHES', defaultValue: 5);
const _injectFailures = bool.fromEnvironment(
  'OCR_FAILURE_INJECTION',
  defaultValue: false,
);
const _processRssSafetyLimit = 700 * 1024 * 1024;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Android native OCR lifecycle and language switching', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('OCR lifecycle test'))),
    );
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      final tempRoot = await Directory.systemTemp.createTemp(
        'ocr-native-lifecycle-',
      );
      addTearDown(() async {
        if (await tempRoot.exists()) await tempRoot.delete(recursive: true);
      });

      final englishBytes = await _renderFixture(
        'DocumentApp OCR English sample 2048',
      );
      final vietnameseBytes = await _renderFixture(
        'Tài liệu tiếng Việt mẫu số 2048',
      );
      final englishPage = OcrImagePage(
        bytes: englishBytes,
        name: 'english-lifecycle.png',
        pageIndex: 0,
      );
      final vietnamesePage = OcrImagePage(
        bytes: vietnameseBytes,
        name: 'vietnamese-lifecycle.png',
        pageIndex: 1,
      );
      final englishHash = sha256.convert(englishBytes).toString();
      final vietnameseHash = sha256.convert(vietnameseBytes).toString();
      final memoryBefore = ProcessInfo.currentRss;
      var sampledPeakRss = memoryBefore;
      final latencySamples = <int>[];
      final outputs = <Map<String, Object>>[];
      final service = OfflineOcrService(temporaryDirectory: tempRoot);

      Future<OcrPageResult> recognize(
        OcrImagePage page,
        OcrLanguage language,
      ) async {
        final watch = Stopwatch()..start();
        final result = await service.recognizeImages([
          page,
        ], language: language);
        watch.stop();
        latencySamples.add(watch.elapsedMilliseconds);
        sampledPeakRss = math.max(sampledPeakRss, ProcessInfo.currentRss);
        outputs.add({
          'language': language.tesseractCode,
          'elapsedMs': watch.elapsedMilliseconds,
          'text': result.single.text,
        });
        return result.single;
      }

      final english = await recognize(englishPage, OcrLanguage.english);
      final vietnamese = await recognize(
        vietnamesePage,
        OcrLanguage.vietnamese,
      );
      final englishAfterSwitch = await recognize(
        englishPage,
        OcrLanguage.english,
      );

      expect(_normalize(english.text), contains('2048'));
      expect(_normalize(vietnamese.text), contains('2048'));
      expect(_normalize(englishAfterSwitch.text), contains('2048'));

      // Same-language reuse should not create a new native handle.
      final repeatedEnglish = await recognize(englishPage, OcrLanguage.english);
      expect(_normalize(repeatedEnglish.text), contains('2048'));

      var currentLanguage = OcrLanguage.english;
      var completedSwitches = 0;
      var stoppedForMemory = false;
      for (var index = 0; index < _switches; index++) {
        if (ProcessInfo.currentRss >= _processRssSafetyLimit) {
          stoppedForMemory = true;
          break;
        }
        currentLanguage = currentLanguage == OcrLanguage.english
            ? OcrLanguage.vietnamese
            : OcrLanguage.english;
        final result = await recognize(
          currentLanguage == OcrLanguage.english ? englishPage : vietnamesePage,
          currentLanguage,
        );
        expect(_normalize(result.text), contains('2048'));
        completedSwitches++;
      }

      final englishGroundTruth = 'DocumentApp OCR English sample 2048';
      final vietnameseGroundTruth = 'Tài liệu tiếng Việt mẫu số 2048';
      final englishCer = _cer(englishGroundTruth, englishAfterSwitch.text);
      final vietnameseCer = _cer(vietnameseGroundTruth, vietnamese.text);

      var invalidLanguageErrorCode = 'not-run';
      if (_injectFailures) {
        final invalidImagePath =
            '${tempRoot.path}${Platform.pathSeparator}english.png';
        await File(invalidImagePath).writeAsBytes(englishBytes, flush: true);
        try {
          await FlutterTesseractOcr.extractText(
            invalidImagePath,
            language: 'missing_lifecycle_model',
          );
          fail('Invalid OCR model language unexpectedly succeeded.');
        } on PlatformException catch (error) {
          invalidLanguageErrorCode = error.code;
          expect(error.code, 'ocr_initialization_failed');
        }
        await File(invalidImagePath).delete();
        final recovered = await recognize(englishPage, OcrLanguage.english);
        expect(_normalize(recovered.text), contains('2048'));
      }

      final concurrent = await Future.wait([
        OfflineOcrService(
          temporaryDirectory: tempRoot,
        ).recognizeImages([englishPage], language: OcrLanguage.english),
        OfflineOcrService(
          temporaryDirectory: tempRoot,
        ).recognizeImages([vietnamesePage], language: OcrLanguage.vietnamese),
      ]);
      expect(concurrent, hasLength(2));
      expect(
        concurrent.every((pages) => pages.single.text.contains('2048')),
        isTrue,
      );

      var cancelled = false;
      var shouldCancel = false;
      try {
        await service.recognizeImages(
          [englishPage, vietnamesePage],
          language: OcrLanguage.english,
          onProgress: (completed, _) {
            if (completed == 1) shouldCancel = true;
          },
          isCancelled: () => shouldCancel,
        );
      } on OcrCancelled {
        cancelled = true;
      }
      expect(cancelled, isTrue);
      expect(await tempRoot.list().toList(), isEmpty);
      expect(sha256.convert(englishBytes).toString(), englishHash);
      expect(sha256.convert(vietnameseBytes).toString(), vietnameseHash);

      final sortedLatencies = [...latencySamples]..sort();
      final middle = sortedLatencies.length ~/ 2;
      final num medianLatencyMs = sortedLatencies.length.isOdd
          ? sortedLatencies[middle]
          : (sortedLatencies[middle - 1] + sortedLatencies[middle]) / 2;
      binding.reportData = {
        'label': _label,
        'environment': {
          'platform': Platform.operatingSystem,
          'switchesRequested': _switches,
          'switchesCompleted': completedSwitches,
          'stoppedForMemorySafety': stoppedForMemory,
          'failureInjectionEnabled': _injectFailures,
        },
        'memory': {
          'processRssBeforeBytes': memoryBefore,
          'sampledPeakProcessRssBytes': sampledPeakRss,
          'processRssDeltaBytes': ProcessInfo.currentRss - memoryBefore,
          'safetyLimitBytes': _processRssSafetyLimit,
        },
        'latency': {
          'sampleCount': latencySamples.length,
          'medianMs': medianLatencyMs,
          'samplesMs': latencySamples,
        },
        'accuracy': {
          'englishCer': englishCer,
          'vietnameseCer': vietnameseCer,
          'englishText': englishAfterSwitch.text,
          'vietnameseText': vietnamese.text,
        },
        'failureInjection': {
          'invalidLanguageErrorCode': invalidLanguageErrorCode,
          'englishRetryAfterFailure': _injectFailures,
        },
        'concurrency': {'twoRequestsCompleted': concurrent.length},
        'cancellation': {
          'cancelledBetweenPages': cancelled,
          'temporaryEntriesAfter': await tempRoot.list().length,
        },
        'sourceIntegrity': {
          'englishPngUnchanged':
              sha256.convert(englishBytes).toString() == englishHash,
          'vietnamesePngUnchanged':
              sha256.convert(vietnameseBytes).toString() == vietnameseHash,
        },
        'outputs': outputs,
      };
    });
  });
}

Future<Uint8List> _renderFixture(String text) async {
  const width = 1500;
  const height = 360;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = Colors.white,
  );
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: const TextStyle(
        color: Colors.black,
        fontFamily: 'NotoSans',
        fontSize: 72,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: width - 100);
  painter.paint(canvas, const Offset(50, 100));
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  if (data == null) throw StateError('Could not render OCR fixture.');
  return Uint8List.fromList(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
}

String _normalize(String value) =>
    value.replaceAll('\r\n', '\n').replaceAll(RegExp(r'\s+'), ' ').trim();

double _cer(String expected, String actual) {
  final expectedRunes = _normalize(expected).runes.toList();
  final actualRunes = _normalize(actual).runes.toList();
  if (expectedRunes.isEmpty) return actualRunes.isEmpty ? 0 : 1;
  final previous = List<int>.generate(actualRunes.length + 1, (index) => index);
  for (var row = 1; row <= expectedRunes.length; row++) {
    var diagonal = previous[0];
    previous[0] = row;
    for (var column = 1; column <= actualRunes.length; column++) {
      final old = previous[column];
      final substitution =
          diagonal +
          (expectedRunes[row - 1] == actualRunes[column - 1] ? 0 : 1);
      previous[column] = math.min(
        math.min(previous[column] + 1, previous[column - 1] + 1),
        substitution,
      );
      diagonal = old;
    }
  }
  return previous.last / expectedRunes.length;
}

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as raster;
import 'package:integration_test/integration_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/services/document_thumbnail_service.dart';
import 'package:document_app/src/services/local_document_library.dart';

const _runLabel = String.fromEnvironment(
  'THUMBNAIL_RUN',
  defaultValue: 'baseline',
);

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('thumbnail memory baseline and codec A/B profile', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('Thumbnail profile'))),
    );
    await tester.pumpAndSettle();

    final results = await tester.runAsync(() async {
      final rssBytesBefore = ProcessInfo.currentRss;
      final library = LocalDocumentLibrary.instance;
      final files = await library.initializeForDisplay();
      if (files == null) throw StateError('Document storage unavailable.');

      final createdItems = <FileItem>[];
      final metrics = <Map<String, Object?>>[];
      try {
        for (final size in const [(4000, 3000), (6000, 4000)]) {
          final fixtureWatch = Stopwatch()..start();
          final bytes = await compute(_createJpegFixture, size);
          fixtureWatch.stop();
          final fixtureEncodeMs = fixtureWatch.elapsedMilliseconds;
          final pixels = size.$1 * size.$2;

          for (
            var sample = 0;
            sample < (pixels <= 12000000 ? 5 : 2);
            sample++
          ) {
            final item = await files.importBytes(
              bytes: bytes,
              name: 'thumbnail-profile-$pixels-$sample.jpg',
            );
            createdItems.add(item);

            final read = await _sampleRss(() => files.read(item));
            final encoded = Uint8List.fromList(read.value);
            final firstRequest = DocumentThumbnailService.instance.load(item);
            final duplicateRequest = DocumentThumbnailService.instance.load(
              item,
            );
            final deduplicated = identical(firstRequest, duplicateRequest);
            expect(deduplicated, isTrue);
            final service = await _sampleRss(() => firstRequest);
            final warm = await _sampleRss(
              () => DocumentThumbnailService.instance.load(item),
            );
            final legacy = await _sampleRss(
              () => compute(_legacyPreviewWithMetrics, encoded),
            );
            final codec = await _sampleRss(
              () => _targetCodecPreviewWithMetrics(encoded),
            );

            metrics.add({
              'pixels': pixels,
              'sample': sample,
              'encodedBytes': encoded.lengthInBytes,
              'fixtureEncodeMs': fixtureEncodeMs,
              'read': read.metrics,
              'legacyAlgorithm': {
                ...legacy.metrics,
                ...legacy.value.metrics,
                'outputBytes': legacy.value.bytes?.lengthInBytes ?? 0,
                'outputSize': _decodedSize(legacy.value.bytes),
              },
              'flutterTargetCodec': {
                ...codec.metrics,
                ...codec.value.metrics,
                'outputBytes': codec.value.bytes?.lengthInBytes ?? 0,
                'outputSize': _decodedSize(codec.value.bytes),
                'pixelDifferenceFromLegacy': _pixelDifference(
                  legacy.value.bytes,
                  codec.value.bytes,
                ),
              },
              'productionService': {
                ...service.metrics,
                'outputBytes': service.value?.length ?? 0,
                'outputSize': _decodedSize(service.value),
                'sourceUnchanged': listEquals(
                  encoded,
                  Uint8List.fromList(await files.read(item)),
                ),
                'duplicateRequestDeduplicated': deduplicated,
              },
              'warmCacheHit': {
                ...warm.metrics,
                'outputBytes': warm.value?.length ?? 0,
              },
            });
          }
        }

        final smallFixtures = <Map<String, Object?>>[];
        for (final fixture in _smallFidelityFixtures()) {
          final item = await files.importBytes(
            bytes: fixture.bytes,
            name: fixture.name,
          );
          createdItems.add(item);
          final encodedBefore = Uint8List.fromList(await files.read(item));
          final firstRequest = DocumentThumbnailService.instance.load(item);
          final production = await firstRequest;
          final native = await _targetCodecPreviewWithMetrics(encodedBefore);
          final nativeBytes = native.bytes;
          var cacheInvalidationCreatesNewFuture = false;
          if (fixture.name == 'thumbnail-profile-alpha.png') {
            DocumentThumbnailService.instance.invalidate(item);
            final rebuiltRequest = DocumentThumbnailService.instance.load(item);
            cacheInvalidationCreatesNewFuture = !identical(
              firstRequest,
              rebuiltRequest,
            );
            expect(cacheInvalidationCreatesNewFuture, isTrue);
            expect(await rebuiltRequest, isNotNull);
          }
          smallFixtures.add({
            'name': fixture.name,
            'sourceBytes': fixture.bytes.length,
            'sourceSha256': crypto.sha256.convert(fixture.bytes).toString(),
            'sourceSize': _decodedSize(fixture.bytes),
            'serviceOutputSize': _decodedSize(production),
            'serviceOutputAlphaPixels': _alphaPixelCount(production),
            'codecOutputSize': _decodedSize(nativeBytes),
            'codecOutputAlphaPixels': _alphaPixelCount(nativeBytes),
            'pixelDifferenceFromProduction': _pixelDifference(
              production,
              nativeBytes,
            ),
            'codecError': native.error,
            'cacheInvalidationCreatesNewFuture':
                cacheInvalidationCreatesNewFuture,
            'sourceUnchanged': listEquals(
              encodedBefore,
              Uint8List.fromList(await files.read(item)),
            ),
          });
        }

        final officeAndPdfFixtures = <(String, Uint8List)>[
          (
            'thumbnail-profile.docx',
            LocalDocumentFactory.docx(text: 'Preview'),
          ),
          (
            'thumbnail-profile.xlsx',
            LocalDocumentFactory.xlsxTemplate('personal-budget'),
          ),
          (
            'thumbnail-profile.pptx',
            LocalDocumentFactory.pptx(text: 'Preview slide'),
          ),
          ('thumbnail-profile-one-page.pdf', await _pdfFixture(['First page'])),
          (
            'thumbnail-profile-three-page.pdf',
            await _pdfFixture(['First page', 'Second page', 'Third page']),
          ),
          ('thumbnail-profile-unsupported.txt', Uint8List.fromList([1, 2, 3])),
        ];
        final documentPreviews = <String, Object?>{};
        Uint8List? singlePagePreview;
        for (final fixture in officeAndPdfFixtures) {
          final item = await files.importBytes(
            bytes: fixture.$2,
            name: fixture.$1,
          );
          createdItems.add(item);
          final preview = await DocumentThumbnailService.instance.load(item);
          final dimensions = _decodedSize(preview);
          if (fixture.$1.endsWith('one-page.pdf')) {
            singlePagePreview = preview;
          }
          documentPreviews[fixture.$1] = {
            'previewAvailable': preview != null,
            'dimensions': dimensions,
          };
        }
        expect(
          _previewAvailable(documentPreviews, 'thumbnail-profile.docx'),
          isTrue,
        );
        expect(
          _previewAvailable(documentPreviews, 'thumbnail-profile.xlsx'),
          isTrue,
        );
        expect(
          _previewAvailable(documentPreviews, 'thumbnail-profile.pptx'),
          isTrue,
        );
        expect(
          _previewAvailable(documentPreviews, 'thumbnail-profile-one-page.pdf'),
          isTrue,
        );
        expect(
          _previewWithinBounds(
            documentPreviews,
            'thumbnail-profile-one-page.pdf',
          ),
          isTrue,
        );
        expect(
          _previewWithinBounds(
            documentPreviews,
            'thumbnail-profile-three-page.pdf',
          ),
          isTrue,
        );
        expect(
          listEquals(
            singlePagePreview,
            await DocumentThumbnailService.instance.load(
              createdItems.firstWhere(
                (item) => item.name == 'thumbnail-profile-three-page.pdf',
              ),
            ),
          ),
          isTrue,
          reason: 'PDF preview must render page one of a multi-page document.',
        );
        expect(
          _previewAvailable(
            documentPreviews,
            'thumbnail-profile-unsupported.txt',
          ),
          isFalse,
        );

        final initialImage = _solidPng(230, 30, 20);
        final lifecycleItem = await files.importBytes(
          bytes: initialImage,
          name: 'thumbnail-profile-lifecycle.png',
        );
        createdItems.add(lifecycleItem);
        final cachedBeforeSave = await DocumentThumbnailService.instance.load(
          lifecycleItem,
        );
        final editedImage = _solidPng(20, 40, 230);
        await files.write(lifecycleItem, editedImage);
        DocumentThumbnailService.instance.invalidate(lifecycleItem);
        final updatedItem = lifecycleItem.copyWith(
          sizeBytes: editedImage.length,
          modifiedAt: lifecycleItem.modifiedAt.add(const Duration(seconds: 1)),
        );
        final cachedAfterSave = await DocumentThumbnailService.instance.load(
          updatedItem,
        );
        expect(cachedAfterSave, isNotNull);
        expect(listEquals(cachedBeforeSave, cachedAfterSave), isFalse);

        final renamedItem = await files.rename(
          updatedItem,
          'thumbnail-profile-lifecycle-renamed.png',
        );
        DocumentThumbnailService.instance.invalidate(updatedItem);
        createdItems
          ..remove(lifecycleItem)
          ..add(renamedItem);
        final cachedAfterRename = await DocumentThumbnailService.instance.load(
          renamedItem,
        );
        expect(listEquals(cachedAfterSave, cachedAfterRename), isTrue);
        DocumentThumbnailService.instance.invalidate(renamedItem);
        await files.delete(renamedItem);
        createdItems.remove(renamedItem);
        final cachedAfterDelete = await DocumentThumbnailService.instance.load(
          renamedItem,
        );
        expect(cachedAfterDelete, isNull);

        final evictionItems = <FileItem>[];
        for (var index = 0; index < 70; index++) {
          final item = await files.importBytes(
            bytes: _solidPng(index, 40, 210 - index),
            name: 'thumbnail-profile-eviction-$index.png',
          );
          createdItems.add(item);
          evictionItems.add(item);
          await DocumentThumbnailService.instance.load(item);
        }
        final cachedEntriesAfterEviction =
            DocumentThumbnailService.instance.cachedEntryCount;
        expect(cachedEntriesAfterEviction, lessThanOrEqualTo(64));
        for (final item in evictionItems) {
          DocumentThumbnailService.instance.invalidate(item);
        }

        final corruption = await files.importBytes(
          bytes: Uint8List.fromList([0xff, 0xd8, 0xff, 0xe1, 0x00]),
          name: 'thumbnail-profile-corrupt.jpg',
        );
        createdItems.add(corruption);
        final corruptOutput = await DocumentThumbnailService.instance.load(
          corruption,
        );
        final corruptSourceUnchanged = listEquals([
          0xff,
          0xd8,
          0xff,
          0xe1,
          0x00,
        ], await files.read(corruption));
        DocumentThumbnailService.instance.invalidate(corruption);
        await files.delete(corruption);
        createdItems.remove(corruption);
        final deletedPreview = await DocumentThumbnailService.instance.load(
          corruption,
        );
        expect(deletedPreview, isNull);

        final rssBytesAfter = ProcessInfo.currentRss;
        return {
          'label': _runLabel,
          'device': {
            'platform': Platform.operatingSystem,
            'rssBytesBefore': rssBytesBefore,
            'rssBytesAfter': rssBytesAfter,
            'rssDeltaBytes': rssBytesAfter - rssBytesBefore,
            'physicalMemoryBytes': await _androidPhysicalMemoryBytes(),
          },
          'samples': metrics,
          'fidelityFixtures': smallFixtures,
          'documentPreviews': documentPreviews,
          'cacheLifecycle': {
            'saveRefreshesPreview': !listEquals(
              cachedBeforeSave,
              cachedAfterSave,
            ),
            'renameKeepsPreview': listEquals(
              cachedAfterSave,
              cachedAfterRename,
            ),
            'deleteRemovesPreview': cachedAfterDelete == null,
          },
          'cacheEntryCountAfter70UniqueImages': cachedEntriesAfterEviction,
          'corruptInput': {
            'expectedNullPreview': corruptOutput == null,
            'deletedFileHasNoPreview': deletedPreview == null,
            'sourceBytesUnchanged': corruptSourceUnchanged,
          },
          'cache': {
            'maxEntries': 64,
            'dedupeSameFile': true,
            'diskThumbnailBytes': 0,
          },
        };
      } finally {
        for (final item in createdItems.reversed) {
          DocumentThumbnailService.instance.invalidate(item);
          await files.delete(item);
        }
      }
    });

    if (results == null) throw StateError('Profile run returned no metrics.');
    binding.reportData = results;
  });
}

typedef _Measured<T> = ({T value, Map<String, Object> metrics});

Future<_Measured<T>> _sampleRss<T>(Future<T> Function() action) async {
  var peakRss = ProcessInfo.currentRss;
  var samples = 0;
  final sampler = Timer.periodic(const Duration(milliseconds: 5), (_) {
    samples++;
    peakRss = math.max(peakRss, ProcessInfo.currentRss);
  });
  final startRss = ProcessInfo.currentRss;
  final watch = Stopwatch()..start();
  try {
    final value = await action();
    watch.stop();
    sampler.cancel();
    final endRss = ProcessInfo.currentRss;
    peakRss = math.max(peakRss, endRss);
    return (
      value: value,
      metrics: {
        'elapsedMs': watch.elapsedMilliseconds,
        'startRssBytes': startRss,
        'sampledPeakRssBytes': peakRss,
        'sampledPeakDeltaBytes': math.max(0, peakRss - startRss),
        'endRssBytes': endRss,
        'sampleCount': samples,
      },
    );
  } finally {
    sampler.cancel();
  }
}

({Uint8List? bytes, Map<String, int> metrics}) _legacyPreviewWithMetrics(
  Uint8List bytes,
) {
  final decodeWatch = Stopwatch()..start();
  final decoded = raster.decodeImage(bytes);
  decodeWatch.stop();
  if (decoded == null) {
    return (
      bytes: null,
      metrics: {'decodeMs': decodeWatch.elapsedMilliseconds},
    );
  }

  const maxDimension = 288;
  final longest = math.max(decoded.width, decoded.height);
  var resized = decoded;
  var resizeMs = 0;
  if (longest > maxDimension) {
    final resizeWatch = Stopwatch()..start();
    resized = raster.copyResize(
      decoded,
      width: math.max(1, (decoded.width * maxDimension / longest).round()),
      height: math.max(1, (decoded.height * maxDimension / longest).round()),
    );
    resizeWatch.stop();
    resizeMs = resizeWatch.elapsedMilliseconds;
  }

  final encodeWatch = Stopwatch()..start();
  final output = Uint8List.fromList(raster.encodePng(resized));
  encodeWatch.stop();
  return (
    bytes: output,
    metrics: {
      'decodeMs': decodeWatch.elapsedMilliseconds,
      'resizeMs': resizeMs,
      'encodeMs': encodeWatch.elapsedMilliseconds,
      'decodedWidth': decoded.width,
      'decodedHeight': decoded.height,
      'decodedRgbaBytesEstimate': decoded.width * decoded.height * 4,
      'outputWidth': resized.width,
      'outputHeight': resized.height,
    },
  );
}

Future<({Uint8List? bytes, Map<String, Object?> metrics, String? error})>
_targetCodecPreviewWithMetrics(Uint8List bytes) async {
  ui.ImmutableBuffer? buffer;
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? frameImage;
  try {
    var watch = Stopwatch()..start();
    buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    watch.stop();
    final metadataMs = watch.elapsedMilliseconds;
    final width = descriptor.width;
    final height = descriptor.height;
    final targetWidth = width >= height && width > 288 ? 288 : null;
    final targetHeight = height >= width && height > 288 ? 288 : null;

    watch = Stopwatch()..start();
    final decodedCodec = await descriptor.instantiateCodec(
      targetWidth: targetWidth,
      targetHeight: targetHeight,
    );
    codec = decodedCodec;
    final frame = await decodedCodec.getNextFrame();
    frameImage = frame.image;
    watch.stop();
    final decodeMs = watch.elapsedMilliseconds;

    watch = Stopwatch()..start();
    final data = await frameImage.toByteData(format: ui.ImageByteFormat.png);
    watch.stop();
    final encodeMs = watch.elapsedMilliseconds;
    final output = data == null
        ? null
        : Uint8List.fromList(data.buffer.asUint8List());

    return (
      bytes: output,
      error: null,
      metrics: {
        'metadataMs': metadataMs,
        'codecDecodeMs': decodeMs,
        'pngEncodeMs': encodeMs,
        'decodedWidth': frameImage.width,
        'decodedHeight': frameImage.height,
        'decodedRgbaBytesEstimate': frameImage.width * frameImage.height * 4,
      },
    );
  } on Object catch (error) {
    return (
      bytes: null,
      error: error.runtimeType.toString(),
      metrics: <String, Object?>{},
    );
  } finally {
    frameImage?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer?.dispose();
  }
}

Uint8List _createJpegFixture((int, int) size) {
  final output = raster.Image(width: size.$1, height: size.$2, numChannels: 3);
  for (var y = 0; y < size.$2; y++) {
    for (var x = 0; x < size.$1; x++) {
      output.setPixelRgb(
        x,
        y,
        (x * 3 + y) & 0xff,
        (x + y * 2) & 0xff,
        ((x ^ y) * 7) & 0xff,
      );
    }
  }
  return Uint8List.fromList(raster.encodeJpg(output, quality: 82));
}

Uint8List _solidPng(int red, int green, int blue) {
  final output = raster.Image(width: 48, height: 24, numChannels: 4);
  for (var y = 0; y < output.height; y++) {
    for (var x = 0; x < output.width; x++) {
      output.setPixelRgba(x, y, red, green, blue, 255);
    }
  }
  return Uint8List.fromList(raster.encodePng(output));
}

List<({String name, Uint8List bytes})> _smallFidelityFixtures() {
  final alpha = raster.Image(width: 48, height: 24, numChannels: 4);
  for (var y = 0; y < alpha.height; y++) {
    for (var x = 0; x < alpha.width; x++) {
      alpha.setPixelRgba(x, y, 240, 30 + x * 2, 20 + y * 3, x * 5);
    }
  }
  final oriented = raster.Image(width: 40, height: 20, numChannels: 3)
    ..exif.imageIfd.orientation = 6;
  for (var y = 0; y < oriented.height; y++) {
    for (var x = 0; x < oriented.width; x++) {
      oriented.setPixelRgb(x, y, x < 20 ? 240 : 10, y * 10, 40);
    }
  }
  return [
    (
      name: 'thumbnail-profile-alpha.png',
      bytes: Uint8List.fromList(raster.encodePng(alpha)),
    ),
    (
      name: 'thumbnail-profile-exif-6.jpg',
      bytes: Uint8List.fromList(raster.encodeJpg(oriented, quality: 100)),
    ),
  ];
}

Map<String, int>? _decodedSize(Uint8List? bytes) {
  if (bytes == null) return null;
  final decoded = raster.decodeImage(bytes);
  if (decoded == null) return null;
  return {'width': decoded.width, 'height': decoded.height};
}

int? _alphaPixelCount(Uint8List? bytes) {
  if (bytes == null) return null;
  final decoded = raster.decodeImage(bytes);
  if (decoded == null || !decoded.hasAlpha) return 0;
  var count = 0;
  for (final pixel in decoded) {
    if (pixel.a < 255) count++;
  }
  return count;
}

Map<String, Object?>? _pixelDifference(
  Uint8List? baselineBytes,
  Uint8List? candidateBytes,
) {
  if (baselineBytes == null || candidateBytes == null) return null;
  final baseline = raster.decodeImage(baselineBytes);
  final candidate = raster.decodeImage(candidateBytes);
  if (baseline == null || candidate == null) return null;
  if (baseline.width != candidate.width ||
      baseline.height != candidate.height) {
    return {
      'sameDimensions': false,
      'baselineWidth': baseline.width,
      'baselineHeight': baseline.height,
      'candidateWidth': candidate.width,
      'candidateHeight': candidate.height,
    };
  }

  var totalAbsoluteChannelError = 0;
  var maxAbsoluteChannelError = 0;
  var channelCount = 0;
  for (var y = 0; y < baseline.height; y++) {
    for (var x = 0; x < baseline.width; x++) {
      final a = baseline.getPixel(x, y);
      final b = candidate.getPixel(x, y);
      for (final pair in [
        (a.r.toInt(), b.r.toInt()),
        (a.g.toInt(), b.g.toInt()),
        (a.b.toInt(), b.b.toInt()),
        (a.a.toInt(), b.a.toInt()),
      ]) {
        final difference = (pair.$1 - pair.$2).abs();
        totalAbsoluteChannelError += difference;
        if (difference > maxAbsoluteChannelError) {
          maxAbsoluteChannelError = difference;
        }
        channelCount++;
      }
    }
  }
  return {
    'sameDimensions': true,
    'meanAbsoluteChannelError': totalAbsoluteChannelError / channelCount,
    'maxAbsoluteChannelError': maxAbsoluteChannelError,
  };
}

Future<int?> _androidPhysicalMemoryBytes() async {
  try {
    final text = await File('/proc/meminfo').readAsString();
    final match = RegExp(
      r'^MemTotal:\s+(\d+)\s+kB',
      multiLine: true,
    ).firstMatch(text);
    final kb = int.tryParse(match?.group(1) ?? '');
    return kb == null ? null : kb * 1024;
  } on Object {
    return null;
  }
}

Future<Uint8List> _pdfFixture(List<String> pageTexts) async {
  final document = pw.Document();
  for (final text in pageTexts) {
    document.addPage(pw.Page(build: (_) => pw.Center(child: pw.Text(text))));
  }
  return Uint8List.fromList(await document.save());
}

bool _previewAvailable(Map<String, Object?> previews, String name) =>
    (previews[name] as Map)['previewAvailable'] == true;

bool _previewWithinBounds(Map<String, Object?> previews, String name) {
  final dimensions = (previews[name] as Map)['dimensions'] as Map;
  return dimensions['width'] <= 288 && dimensions['height'] <= 288;
}

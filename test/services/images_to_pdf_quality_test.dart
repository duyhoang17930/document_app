import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/scan/engine_scan.dart';
import 'package:document_app/src/services/offline_document_tool_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf_document/pdf_document.dart' as pdf_document;

Future<void> main() async {
  test('Images to PDF baseline quality and performance', () async {
    final root = await Directory.systemTemp.createTemp('images-to-pdf-');
    addTearDown(() => root.delete(recursive: true));
    final fixtures = _fixtures();
    final files = <FileItem>[];
    final sourceBytes = <String, Uint8List>{};
    for (final fixture in fixtures) {
      final file = File('${root.path}${Platform.pathSeparator}${fixture.name}');
      await file.writeAsBytes(fixture.bytes, flush: true);
      sourceBytes[file.path] = fixture.bytes;
      files.add(
        FileItem(
          id: file.path,
          name: fixture.name,
          type: DocumentFileType.image,
          location: SandboxLocation(file.path),
          sizeBytes: fixture.bytes.length,
          modifiedAt: DateTime.now(),
        ),
      );
    }

    final service = OfflineDocumentToolService(
      fileService: SandboxFileService(root: root),
    );
    final output = await service.imagesToPdf(files);
    final document = pdf_document.PdfDocument.open(output);
    expect(document.pageCount, fixtures.length);
    final pageSizes = [
      for (var index = 0; index < document.pageCount; index++)
        (
          document.pages[index].mediaBox.width,
          document.pages[index].mediaBox.height,
        ),
    ];
    final sourceUnchanged = <String, bool>{};
    for (final entry in sourceBytes.entries) {
      sourceUnchanged[entry.key] = _sameBytes(
        await File(entry.key).readAsBytes(),
        entry.value,
      );
    }

    final benchmark = <Map<String, Object>>[];
    for (final count in [1, 10, 30, 50]) {
      final selected = [
        for (var index = 0; index < count; index++) files[index % files.length],
      ];
      final watch = Stopwatch()..start();
      final beforeRss = ProcessInfo.currentRss;
      final bytes = await service.imagesToPdf(selected);
      final elapsed = watch.elapsedMilliseconds;
      benchmark.add({
        'images': count,
        'elapsedMs': elapsed,
        'outputBytes': bytes.length,
        'rssDelta': ProcessInfo.currentRss - beforeRss,
        'pageCount': pdf_document.PdfDocument.open(bytes).pageCount,
      });
    }

    final report = {
      'fixtureCount': fixtures.length,
      'pageSizes': [
        for (final size in pageSizes) {'width': size.$1, 'height': size.$2},
      ],
      'outputBytes': output.length,
      'jpegDirectEmbed': _contains(output, fixtures.first.bytes),
      'jpegDctDecode': _containsAscii(output, '/DCTDecode'),
      'pngAlphaMask': _containsAscii(output, '/SMask'),
      'sourceUnchanged': sourceUnchanged.values.every((value) => value),
      'benchmark': benchmark,
      'note': 'After targeted Images-to-PDF fix.',
    };
    final artifact = File(
      'docs/reports/artifacts/images_to_pdf_benchmark/after_metrics.json',
    );
    await artifact.parent.create(recursive: true);
    await artifact.writeAsString(
      const JsonEncoder.withIndent('  ').convert(report),
    );

    expect(sourceUnchanged.values, everyElement(isTrue));
    expect(_contains(output, fixtures.first.bytes), isTrue);
    expect(_containsAscii(output, '/DCTDecode'), isTrue);
    expect(_containsAscii(output, '/SMask'), isTrue);
    expect(benchmark, hasLength(4));
  });

  test(
    'rejects unsafe images, cancels, and isolates concurrent conversions',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'images-to-pdf-safety-',
      );
      addTearDown(() => root.delete(recursive: true));
      final fixtures = _fixtures();
      final files = <FileItem>[];
      for (final fixture in fixtures.take(2)) {
        final file = File(
          '${root.path}${Platform.pathSeparator}${fixture.name}',
        );
        await file.writeAsBytes(fixture.bytes, flush: true);
        files.add(
          FileItem(
            id: file.path,
            name: fixture.name,
            type: DocumentFileType.image,
            location: SandboxLocation(file.path),
            sizeBytes: fixture.bytes.length,
            modifiedAt: DateTime.now(),
          ),
        );
      }

      expect(
        () => const DefaultImageToPdfService().convert(
          <Uint8List>[],
          options: ImageToPdfOptions(maxTotalPixels: 1),
        ),
        returnsNormally,
      );
      expect(
        () => const DefaultImageToPdfService().convert([
          fixtures.first.bytes,
        ], options: ImageToPdfOptions(maxPixelsPerImage: 1)),
        throwsA(isA<FormatException>()),
      );

      final service = OfflineDocumentToolService(
        fileService: SandboxFileService(root: root),
      );
      await expectLater(
        service.imagesToPdf(files, isCancelled: () => true),
        throwsA(isA<PdfToolCancelled>()),
      );

      final outputs = await Future.wait([
        service.imagesToPdf([files[0]]),
        service.imagesToPdf([files[1]]),
      ]);
      expect(outputs, hasLength(2));
      expect(
        outputs.map((bytes) => pdf_document.PdfDocument.open(bytes).pageCount),
        everyElement(1),
      );
    },
  );

  test('preserves all EXIF orientation variants in page geometry', () async {
    final fixtures = [
      for (var orientation = 1; orientation <= 8; orientation++)
        _Fixture(
          'orientation-$orientation.jpg',
          _jpeg(240, 360, orientation: orientation),
        ),
    ];
    final output = await const DefaultImageToPdfService().convert([
      for (final fixture in fixtures) fixture.bytes,
    ]);
    final document = pdf_document.PdfDocument.open(output);
    expect(document.pageCount, 8);
    for (var index = 0; index < fixtures.length; index++) {
      final page = document.pages[index];
      final isLandscape = index >= 4;
      expect(page.mediaBox.width > page.mediaBox.height, isLandscape);
    }
  });
}

final class _Fixture {
  const _Fixture(this.name, this.bytes);

  final String name;
  final Uint8List bytes;
}

List<_Fixture> _fixtures() => [
  _Fixture('portrait.jpg', _jpeg(240, 360, orientation: 1)),
  _Fixture('landscape.jpg', _jpeg(360, 240, orientation: 1)),
  _Fixture('exif-90.jpg', _jpeg(240, 360, orientation: 6)),
  _Fixture('exif-180.jpg', _jpeg(240, 360, orientation: 3)),
  _Fixture('exif-270.jpg', _jpeg(240, 360, orientation: 8)),
  _Fixture('mirrored.jpg', _jpeg(360, 240, orientation: 2)),
  _Fixture('transparent.png', _png(320, 180, transparent: true)),
  _Fixture('high-resolution.jpg', _jpeg(1600, 1000, orientation: 1)),
];

Uint8List _jpeg(int width, int height, {required int orientation}) {
  final image = _pattern(width, height, alpha: false);
  image.exif.imageIfd.orientation = orientation;
  return Uint8List.fromList(img.encodeJpg(image, quality: 96));
}

Uint8List _png(int width, int height, {required bool transparent}) {
  return Uint8List.fromList(
    img.encodePng(_pattern(width, height, alpha: transparent)),
  );
}

img.Image _pattern(int width, int height, {required bool alpha}) {
  final image = img.Image(width: width, height: height, numChannels: 4);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final inTopLeft = x < width ~/ 2 && y < height ~/ 2;
      final inTopRight = x >= width ~/ 2 && y < height ~/ 2;
      final color = inTopLeft
          ? const [230, 50, 60]
          : inTopRight
          ? const [40, 110, 235]
          : const [40, 180, 100];
      final a = alpha && x > width ~/ 3 && y > height ~/ 3 ? 90 : 255;
      image.setPixelRgba(x, y, color[0], color[1], color[2], a);
    }
  }
  for (var x = 0; x < width; x += 8) {
    for (var y = 0; y < height; y++) {
      image.setPixelRgba(x, y, 250, 250, 250, 255);
    }
  }
  return image;
}

bool _contains(List<int> haystack, List<int> needle) {
  if (needle.isEmpty || needle.length > haystack.length) return false;
  for (var start = 0; start <= haystack.length - needle.length; start++) {
    var matches = true;
    for (var index = 0; index < needle.length; index++) {
      if (haystack[start + index] != needle[index]) {
        matches = false;
        break;
      }
    }
    if (matches) return true;
  }
  return false;
}

bool _containsAscii(List<int> bytes, String value) =>
    _contains(bytes, utf8.encode(value));

bool _sameBytes(List<int> first, List<int> second) =>
    first.length == second.length &&
    first.asMap().entries.every((entry) => entry.value == second[entry.key]);

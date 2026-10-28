import 'dart:io';
import 'dart:typed_data';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/services/offline_document_tool_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:pdf_document/pdf_document.dart' as pdf_document;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Images to PDF Android profile quality and memory gates', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final root = await Directory.systemTemp.createTemp('images-to-pdf-');
      addTearDown(() async {
        if (await root.exists()) await root.delete(recursive: true);
      });

      final fixtures = _fixtures();
      final files = <FileItem>[];
      for (final fixture in fixtures) {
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

      final service = OfflineDocumentToolService(
        fileService: SandboxFileService(root: root),
      );
      final output = await service.imagesToPdf(files);
      final document = pdf_document.PdfDocument.open(output);
      expect(document.pageCount, fixtures.length);
      for (var index = 0; index < fixtures.length; index++) {
        final page = document.pages[index];
        final shouldBeLandscape = index >= 4;
        expect(page.mediaBox.width > page.mediaBox.height, shouldBeLandscape);
      }
      expect(_contains(output, fixtures.first.bytes), isTrue);
      expect(_containsAscii(output, '/DCTDecode'), isTrue);
      expect(_containsAscii(output, '/SMask'), isTrue);

      final benchmark = <Map<String, Object>>[];
      for (final count in [1, 10, 30, 50]) {
        final selected = [
          for (var index = 0; index < count; index++)
            files[index % files.length],
        ];
        final watch = Stopwatch()..start();
        final beforeRss = ProcessInfo.currentRss;
        final bytes = await service.imagesToPdf(selected);
        benchmark.add({
          'images': count,
          'elapsedMs': watch.elapsedMilliseconds,
          'outputBytes': bytes.length,
          'rssDelta': ProcessInfo.currentRss - beforeRss,
          'pageCount': pdf_document.PdfDocument.open(bytes).pageCount,
        });
      }

      binding.reportData = {
        'fixtureCount': fixtures.length,
        'pageSizes': [
          for (final page in document.pages)
            {'width': page.mediaBox.width, 'height': page.mediaBox.height},
        ],
        'outputBytes': output.length,
        'jpegDirectEmbed': _contains(output, fixtures.first.bytes),
        'jpegDctDecode': _containsAscii(output, '/DCTDecode'),
        'pngAlphaMask': _containsAscii(output, '/SMask'),
        'benchmark': benchmark,
        'note': 'Android profile Images-to-PDF runtime benchmark.',
      };
    });
  });
}

final class _Fixture {
  const _Fixture(this.name, this.bytes);

  final String name;
  final Uint8List bytes;
}

List<_Fixture> _fixtures() => [
  for (var orientation = 1; orientation <= 8; orientation++)
    _Fixture(
      'orientation-$orientation.jpg',
      _jpeg(240, 360, orientation: orientation),
    ),
  _Fixture('transparent.png', _png(320, 180)),
];

Uint8List _jpeg(int width, int height, {required int orientation}) {
  final image = _pattern(width, height, alpha: false);
  image.exif.imageIfd.orientation = orientation;
  return Uint8List.fromList(img.encodeJpg(image, quality: 96));
}

Uint8List _png(int width, int height) =>
    Uint8List.fromList(img.encodePng(_pattern(width, height, alpha: true)));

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
    _contains(bytes, value.codeUnits);

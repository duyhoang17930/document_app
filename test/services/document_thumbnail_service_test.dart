import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as raster;
import 'package:document_app/src/services/document_thumbnail_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('thumbnail image decoder', () {
    test('keeps portrait and landscape aspect ratios within 288 px', () async {
      for (final size in const [(1200, 600), (600, 1200)]) {
        final source = raster.Image(
          width: size.$1,
          height: size.$2,
          numChannels: 3,
        );
        for (var y = 0; y < source.height; y++) {
          for (var x = 0; x < source.width; x++) {
            source.setPixelRgb(x, y, x * 255 ~/ source.width, 80, 150);
          }
        }
        final bytes = Uint8List.fromList(raster.encodeJpg(source, quality: 90));

        final preview = await decodeThumbnailImage(bytes);
        final decoded = raster.decodeImage(preview!);

        expect(decoded!.width, lessThanOrEqualTo(288));
        expect(decoded.height, lessThanOrEqualTo(288));
        expect(
          decoded.width / decoded.height,
          closeTo(size.$1 / size.$2, 0.01),
        );
      }
    });

    test('honors EXIF orientations 1, 3, 6 and 8', () async {
      for (final orientation in const [1, 3, 6, 8]) {
        final source = raster.Image(width: 40, height: 20, numChannels: 3)
          ..exif.imageIfd.orientation = orientation;
        for (var y = 0; y < source.height; y++) {
          for (var x = 0; x < source.width; x++) {
            source.setPixelRgb(
              x,
              y,
              x < 20 ? 230 : 15,
              y < 10 ? 40 : 190,
              (x * 3 + y * 5) & 0xff,
            );
          }
        }
        final bytes = Uint8List.fromList(
          raster.encodeJpg(source, quality: 100),
        );
        final expected = raster.decodeImage(bytes)!;
        final preview = await decodeThumbnailImage(bytes);
        final actual = raster.decodeImage(preview!);

        expect(
          actual!.width,
          expected.width,
          reason: 'orientation $orientation',
        );
        expect(
          actual.height,
          expected.height,
          reason: 'orientation $orientation',
        );
        expect(
          _maximumPixelChannelDifference(expected, actual),
          lessThanOrEqualTo(4),
          reason: 'orientation $orientation',
        );
      }
    });

    test('preserves PNG alpha channel', () async {
      final source = raster.Image(width: 48, height: 24, numChannels: 4);
      for (var y = 0; y < source.height; y++) {
        for (var x = 0; x < source.width; x++) {
          source.setPixelRgba(x, y, 220, 30 + x * 2, 20 + y * 3, x * 5);
        }
      }
      final bytes = Uint8List.fromList(raster.encodePng(source));

      final preview = await decodeThumbnailImage(bytes);
      final actual = raster.decodeImage(preview!);

      expect(actual!.width, source.width);
      expect(actual.height, source.height);
      for (var y = 0; y < source.height; y++) {
        for (var x = 0; x < source.width; x++) {
          expect(actual.getPixel(x, y).a, source.getPixel(x, y).a);
        }
      }
    });

    test('returns null for malformed or truncated image data', () async {
      expect(
        await decodeThumbnailImage(Uint8List.fromList([0xff, 0xd8, 0xff])),
        isNull,
      );
    });

    test('applies encoded-byte and decoded-pixel budgets', () {
      const maxBytes = 64 * 1024 * 1024;
      expect(thumbnailSourceBytesWithinBudget(0), isTrue);
      expect(thumbnailSourceBytesWithinBudget(maxBytes), isTrue);
      expect(thumbnailSourceBytesWithinBudget(maxBytes + 1), isFalse);
      expect(thumbnailDimensionsWithinBudget(8000, 6000), isTrue);
      expect(thumbnailDimensionsWithinBudget(8001, 6000), isFalse);
      expect(thumbnailDimensionsWithinBudget(0, 1), isFalse);
    });
  });
}

int _maximumPixelChannelDifference(raster.Image first, raster.Image second) {
  var maximum = 0;
  for (var y = 0; y < first.height; y++) {
    for (var x = 0; x < first.width; x++) {
      final a = first.getPixel(x, y);
      final b = second.getPixel(x, y);
      for (final difference in [
        (a.r - b.r).abs(),
        (a.g - b.g).abs(),
        (a.b - b.b).abs(),
        (a.a - b.a).abs(),
      ]) {
        if (difference > maximum) maximum = difference.toInt();
      }
    }
  }
  return maximum;
}

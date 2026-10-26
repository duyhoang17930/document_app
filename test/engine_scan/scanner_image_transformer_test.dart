import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:document_app/engines/scan/engine_scan.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test('preserves source bytes when scan image edits are a no-op', () {
    final source = img.Image(width: 120, height: 80);
    source.clear(img.ColorRgb8(32, 96, 160));
    final png = Uint8List.fromList(img.encodePng(source));
    final jpeg = Uint8List.fromList(img.encodeJpg(source, quality: 70));
    const transformer = ScanImageTransformer();

    for (final bytes in [png, jpeg]) {
      expect(transformer.transform(bytes), orderedEquals(bytes));
      expect(
        transformer.transform(
          bytes,
          rotationQuarterTurns: 4,
          cropBounds: const Rect.fromLTRB(0, 0, 1, 1),
          maxDimension: 200,
        ),
        orderedEquals(bytes),
      );
    }
  });
}

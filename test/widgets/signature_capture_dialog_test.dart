import 'package:document_app/src/widgets/signature_capture_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'signature export scales phone coordinates and keeps transparent crop',
    () async {
      final bytes = await renderHandwrittenSignaturePng(
        displaySize: const Size(320, 130),
        strokes: const [
          [Offset(24, 92), Offset(120, 46), Offset(280, 78)],
        ],
      );

      expect(bytes, isNotNull);
      final rendered = image.decodePng(bytes!);
      expect(rendered, isNotNull);
      expect(rendered!.width, greaterThan(400));
      expect(rendered.height, greaterThan(80));
      expect(rendered.getPixel(0, 0).a, 0);
      expect(rendered.any((pixel) => pixel.a > 0), isTrue);
    },
  );

  test('empty signature does not create a PDF image', () async {
    expect(
      await renderHandwrittenSignaturePng(
        displaySize: const Size(320, 130),
        strokes: const [],
      ),
      isNull,
    );
  });
}

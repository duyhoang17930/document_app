import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:document_app/engines/scan/engine_scan.dart';

void main() {
  test('runs real bundled Tesseract OCR on a generated sample image', () async {
    const service = OfflineOcrService();
    if (!service.isSupported) return;

    final image = img.Image(width: 1400, height: 300);
    image.clear(img.ColorRgb8(255, 255, 255));
    img.drawString(
      image,
      'OFFLINE OCR TEST',
      font: img.arial48,
      x: 60,
      y: 100,
      color: img.ColorRgb8(0, 0, 0),
    );

    final result = await service.recognizeImages([
      OcrImagePage(
        bytes: Uint8List.fromList(img.encodePng(image)),
        name: 'offline-ocr-sample.png',
        pageIndex: 0,
      ),
    ], language: OcrLanguage.english);

    expect(result, hasLength(1));
    expect(result.single.text.toUpperCase(), contains('OFFLINE'));
    expect(result.single.text.toUpperCase(), contains('OCR'));
  });
}

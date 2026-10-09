import 'dart:typed_data';

import 'package:image/image.dart' as img;

final class ScanImageTransformer {
  const ScanImageTransformer();

  Uint8List transform(
    List<int> bytes, {
    int rotationQuarterTurns = 0,
    bool grayscale = false,
    bool crop = false,
  }) {
    final decoded = img.decodeImage(Uint8List.fromList(bytes));
    if (decoded == null) return Uint8List.fromList(bytes);
    var output = decoded;
    if (grayscale) output = img.grayscale(output);
    if (rotationQuarterTurns != 0) {
      output = img.copyRotate(output, angle: rotationQuarterTurns * 90);
    }
    if (crop && output.width > 20 && output.height > 20) {
      final x = (output.width * 0.05).round();
      final y = (output.height * 0.05).round();
      output = img.copyCrop(
        output,
        x: x,
        y: y,
        width: output.width - (x * 2),
        height: output.height - (y * 2),
      );
    }
    return Uint8List.fromList(img.encodePng(output));
  }
}

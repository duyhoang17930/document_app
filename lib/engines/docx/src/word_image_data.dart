import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as image;

class WordImageData {
  const WordImageData(this.bytes, this.width, this.height);
  final Uint8List bytes;
  final double width;
  final double height;
}

/// Run in a worker isolate. Normalize supported raster formats to embedded PNG.
WordImageData prepareWordImage(Uint8List bytes) {
  try {
    return _prepareWordImage(bytes);
  } catch (_) {
    throw const FormatException('Invalid or unsupported image.');
  }
}

WordImageData _prepareWordImage(Uint8List bytes) {
  if (bytes.isEmpty || bytes.length > 20 * 1024 * 1024) {
    throw const FormatException('Invalid image size.');
  }
  final decoder = image.findDecoderForData(bytes);
  final info = decoder?.startDecode(bytes);
  if (info == null ||
      info.width < 1 ||
      info.height < 1 ||
      info.width * info.height > 16000000) {
    throw const FormatException('Invalid image dimensions.');
  }
  final decoded = decoder!.decodeFrame(0);
  if (decoded == null) throw const FormatException('Invalid image.');
  final oriented = image.bakeOrientation(decoded);
  final scale = math.min(1.0, 4096 / math.max(oriented.width, oriented.height));
  final raster = scale == 1
      ? oriented
      : image.copyResize(
          oriented,
          width: math.max(1, (oriented.width * scale).round()),
          height: math.max(1, (oriented.height * scale).round()),
        );
  final displayScale = math.min(
    1.0,
    480 / math.max(raster.width, raster.height),
  );
  final encoded = Uint8List.fromList(image.encodePng(raster));
  if (encoded.length > 20 * 1024 * 1024) {
    throw const FormatException('Image too large.');
  }
  return WordImageData(
    encoded,
    math.max(1, raster.width * displayScale),
    math.max(1, raster.height * displayScale),
  );
}

import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:image/image.dart' as img;

final class ScanImageTransformer {
  const ScanImageTransformer();

  Uint8List transform(
    List<int> bytes, {
    int rotationQuarterTurns = 0,
    bool grayscale = false,
    bool crop = false,
    Rect? cropBounds,
    int? maxDimension,
  }) {
    final decoded = img.decodeImage(Uint8List.fromList(bytes));
    if (decoded == null) return Uint8List.fromList(bytes);
    final hasCropBounds =
        cropBounds != null &&
        (cropBounds.left.clamp(0, 1) > 0 ||
            cropBounds.top.clamp(0, 1) > 0 ||
            cropBounds.right.clamp(0, 1) < 1 ||
            cropBounds.bottom.clamp(0, 1) < 1);
    final hasDefaultCrop =
        cropBounds == null && crop && decoded.width > 20 && decoded.height > 20;
    final needsResize =
        maxDimension != null &&
        maxDimension > 0 &&
        (decoded.width > maxDimension || decoded.height > maxDimension);
    if (!grayscale &&
        rotationQuarterTurns % 4 == 0 &&
        !hasCropBounds &&
        !hasDefaultCrop &&
        !needsResize) {
      return Uint8List.fromList(bytes);
    }

    var output = decoded;
    if (grayscale) output = img.grayscale(output);
    if (rotationQuarterTurns != 0) {
      output = img.copyRotate(output, angle: rotationQuarterTurns * 90);
    }
    if (cropBounds != null) {
      final left = (cropBounds.left.clamp(0, 1) * output.width).round().clamp(
        0,
        output.width - 1,
      );
      final top = (cropBounds.top.clamp(0, 1) * output.height).round().clamp(
        0,
        output.height - 1,
      );
      final right = (cropBounds.right.clamp(0, 1) * output.width).round().clamp(
        left + 1,
        output.width,
      );
      final bottom = (cropBounds.bottom.clamp(0, 1) * output.height)
          .round()
          .clamp(top + 1, output.height);
      output = img.copyCrop(
        output,
        x: left,
        y: top,
        width: right - left,
        height: bottom - top,
      );
    } else if (crop && output.width > 20 && output.height > 20) {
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
    if (maxDimension != null &&
        maxDimension > 0 &&
        (output.width > maxDimension || output.height > maxDimension)) {
      final scale =
          maxDimension /
          (output.width > output.height ? output.width : output.height);
      output = img.copyResize(
        output,
        width: (output.width * scale).round(),
        height: (output.height * scale).round(),
        interpolation: img.Interpolation.linear,
      );
    }
    return Uint8List.fromList(img.encodePng(output));
  }

  Future<Uint8List> transformInBackground(
    Uint8List bytes, {
    int rotationQuarterTurns = 0,
    bool grayscale = false,
    bool crop = false,
    Rect? cropBounds,
    int? maxDimension,
  }) {
    final bounds = cropBounds == null
        ? null
        : <double>[
            cropBounds.left,
            cropBounds.top,
            cropBounds.right,
            cropBounds.bottom,
          ];
    return Isolate.run(
      () => _transformInIsolate((
        bytes: bytes,
        rotationQuarterTurns: rotationQuarterTurns,
        grayscale: grayscale,
        crop: crop,
        cropBounds: bounds,
        maxDimension: maxDimension,
      )),
    );
  }
}

Uint8List _transformInIsolate(
  ({
    Uint8List bytes,
    int rotationQuarterTurns,
    bool grayscale,
    bool crop,
    List<double>? cropBounds,
    int? maxDimension,
  })
  input,
) {
  final bounds = input.cropBounds;
  return const ScanImageTransformer().transform(
    input.bytes,
    rotationQuarterTurns: input.rotationQuarterTurns,
    grayscale: input.grayscale,
    crop: input.crop,
    cropBounds: bounds == null
        ? null
        : Rect.fromLTRB(bounds[0], bounds[1], bounds[2], bounds[3]),
    maxDimension: input.maxDimension,
  );
}

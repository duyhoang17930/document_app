import 'dart:async';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

final class ImageToPdfOptions {
  const ImageToPdfOptions({
    this.maxImageBytes = 64 * 1024 * 1024,
    this.maxTotalImageBytes = 512 * 1024 * 1024,
    this.maxPixelsPerImage = 40 * 1000 * 1000,
    this.maxTotalPixels = 250 * 1000 * 1000,
  });

  final int maxImageBytes;
  final int maxTotalImageBytes;
  final int maxPixelsPerImage;
  final int maxTotalPixels;
}

final class ImageToPdfCancelled implements Exception {
  const ImageToPdfCancelled();
}

abstract interface class ImageToPdfService {
  Future<Uint8List> convert(
    List<Uint8List> images, {
    ImageToPdfOptions options = const ImageToPdfOptions(),
    bool Function()? isCancelled,
    void Function(int completed, int total)? onProgress,
  });
}

final class DefaultImageToPdfService implements ImageToPdfService {
  const DefaultImageToPdfService();

  @override
  Future<Uint8List> convert(
    List<Uint8List> images, {
    ImageToPdfOptions options = const ImageToPdfOptions(),
    bool Function()? isCancelled,
    void Function(int completed, int total)? onProgress,
  }) {
    return convertStream(
      Stream<Uint8List>.fromIterable(images),
      totalImages: images.length,
      options: options,
      isCancelled: isCancelled,
      onProgress: onProgress,
    );
  }

  Future<Uint8List> convertStream(
    Stream<Uint8List> images, {
    required int totalImages,
    ImageToPdfOptions options = const ImageToPdfOptions(),
    bool Function()? isCancelled,
    void Function(int completed, int total)? onProgress,
  }) async {
    if (totalImages < 0) {
      throw const FormatException('The image count is invalid.');
    }
    if (options.maxImageBytes <= 0 ||
        options.maxTotalImageBytes <= 0 ||
        options.maxPixelsPerImage <= 0 ||
        options.maxTotalPixels <= 0) {
      throw const FormatException('The image conversion limits are invalid.');
    }

    final document = pw.Document();
    var completed = 0;
    var totalImageBytes = 0;
    var totalPixels = 0;
    await for (final bytes in images) {
      _throwIfCancelled(isCancelled);
      if (completed >= totalImages) {
        throw const FormatException('More images were supplied than expected.');
      }
      if (bytes.isEmpty || bytes.length > options.maxImageBytes) {
        throw const FormatException('An image is too large or empty.');
      }
      late final pw.MemoryImage image;
      try {
        image = pw.MemoryImage(bytes);
      } on Object {
        throw const FormatException(
          'The selected image format is unsupported or corrupted.',
        );
      }
      final width = image.width;
      final height = image.height;
      if (width == null || height == null || width <= 0 || height <= 0) {
        throw const FormatException('The selected image has no dimensions.');
      }
      totalImageBytes += bytes.length;
      if (totalImageBytes > options.maxTotalImageBytes) {
        throw const FormatException(
          'The selected images are too large to convert safely.',
        );
      }
      if (width * height > options.maxPixelsPerImage) {
        throw const FormatException(
          'An image contains too many pixels to convert safely.',
        );
      }
      totalPixels += width * height;
      if (totalPixels > options.maxTotalPixels) {
        throw const FormatException(
          'The selected images contain too many pixels to convert safely.',
        );
      }

      final pageFormat = width > height
          ? PdfPageFormat.a4.landscape
          : PdfPageFormat.a4;
      document.addPage(
        pw.Page(
          pageFormat: pageFormat,
          build: (context) =>
              pw.Center(child: pw.Image(image, fit: pw.BoxFit.contain)),
        ),
      );
      completed++;
      onProgress?.call(completed, totalImages);
    }

    if (completed != totalImages) {
      throw const FormatException('The image stream ended unexpectedly.');
    }
    _throwIfCancelled(isCancelled);
    return document.save();
  }

  void _throwIfCancelled(bool Function()? isCancelled) {
    if (isCancelled?.call() ?? false) {
      throw const ImageToPdfCancelled();
    }
  }
}

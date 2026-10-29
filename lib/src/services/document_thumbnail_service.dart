import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:pdfrx/pdfrx.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';

import 'local_document_library.dart';
import 'office_pdf_exporter.dart';
import 'word_pdf/word_pdf_service.dart';

const _maxThumbnailSourceBytes = 64 * 1024 * 1024;
const _maxThumbnailImagePixels = 48 * 1000 * 1000;
const _maxThumbnailDimension = 288;
const _maxThumbnailEncodedBytes = 512 * 1024;

/// Bounded, serialized thumbnail work prevents a library grid from opening
/// every document at once. Metadata changes produce a new cache entry.
class DocumentThumbnailService {
  static final instance = DocumentThumbnailService();
  final _cache = <String, Future<Uint8List?>>{};
  Future<void> _pending = Future.value();
  int _cacheHitCount = 0;
  int _cacheMissCount = 0;
  int _pendingFutureCount = 0;

  @visibleForTesting
  int get cachedEntryCount => _cache.length;

  @visibleForTesting
  int get cacheHitCount => _cacheHitCount;

  @visibleForTesting
  int get cacheMissCount => _cacheMissCount;

  @visibleForTesting
  int get pendingFutureCount => _pendingFutureCount;

  void invalidate(FileItem item) {
    final location = item.location;
    if (location is! SandboxLocation) return;
    final prefix = '${location.path}:';
    _cache.removeWhere((key, _) => key.startsWith(prefix));
  }

  Future<Uint8List?> load(FileItem item) {
    final location = item.location;
    if (location is! SandboxLocation) return Future.value();
    final key =
        '${location.path}:${item.sizeBytes}:${item.modifiedAt.microsecondsSinceEpoch}:grid-v5';
    final cached = _cache[key];
    if (cached != null) {
      _cacheHitCount++;
      return cached;
    }
    _cacheMissCount++;
    if (_cache.length >= 64) _cache.remove(_cache.keys.first);
    _pendingFutureCount++;
    final future = _pending.then((_) => _render(item));
    _pending = future.then<void>(
      (_) {
        _pendingFutureCount--;
      },
      onError: (Object _, StackTrace __) {
        _pendingFutureCount--;
      },
    );
    return _cache[key] = future;
  }

  Future<Uint8List?> _render(FileItem item) async {
    try {
      final library = LocalDocumentLibrary.instance;
      final files = library.fileService ?? await library.initializeForDisplay();
      if (files == null) return null;
      const officeTypes = {
        DocumentFileType.docx,
        DocumentFileType.xlsx,
        DocumentFileType.pptx,
      };
      if (officeTypes.contains(item.type) &&
          !thumbnailSourceBytesWithinBudget(item.sizeBytes)) {
        return null;
      }
      if (item.type == DocumentFileType.image &&
          !thumbnailSourceBytesWithinBudget(item.sizeBytes)) {
        return null;
      }
      final fileBytes = await files.read(item);
      if (item.type == DocumentFileType.image &&
          !thumbnailSourceBytesWithinBudget(fileBytes.length)) {
        return null;
      }
      final bytes = fileBytes is Uint8List
          ? fileBytes
          : Uint8List.fromList(fileBytes);
      if (item.type == DocumentFileType.image) {
        return await decodeThumbnailImage(bytes);
      }
      if (officeTypes.contains(item.type)) {
        if (!thumbnailSourceBytesWithinBudget(bytes.lengthInBytes)) return null;
        // Render from the current file contents instead of using an optional,
        // potentially stale thumbnail stored in docProps.
        final pdfBytes = await _officePdfPreview(bytes, item.type);
        if (!thumbnailSourceBytesWithinBudget(pdfBytes.lengthInBytes)) {
          return null;
        }
        return await _renderPdfFirstPage(pdfBytes);
      }
      if (item.type != DocumentFileType.pdf) return null;
      return await _renderPdfFirstPage(bytes);
    } catch (_) {
      // Locked, unavailable or unsupported documents use the bundled placeholder.
      return null;
    }
  }

  Future<Uint8List> _officePdfPreview(
    Uint8List bytes,
    DocumentFileType type,
  ) async {
    if (type == DocumentFileType.docx) {
      // Use the editor's paginated layout, including styles, drawings and images.
      // The simplified Office exporter cannot reproduce the Word page layout.
      while (true) {
        try {
          return await const WordPdfService().previewFirstPage(bytes);
        } on WordPdfCancelled {
          // An explicit export takes priority. Wait for its renderer to finish
          // and retry instead of caching a permanent placeholder for this file.
        }
      }
    }
    final package = OoxmlPackage.open(bytes);
    switch (type) {
      case DocumentFileType.xlsx:
        return OfficePdfExporter.spreadsheet(
          SpreadsheetDocument(package),
          preserveLayout: true,
          firstPageOnly: true,
        );
      case DocumentFileType.pptx:
        return OfficePdfExporter.presentation(
          PresentationDocument(package),
          firstPageOnly: true,
        );
      default:
        throw StateError('No Office page renderer for $type');
    }
  }

  Future<Uint8List?> _renderPdfFirstPage(Uint8List bytes) async {
    final document = await PdfDocument.openData(bytes);
    try {
      if (document.pages.isEmpty) return null;
      final page = document.pages.first;
      final longestSide = math.max(page.width, page.height);
      if (longestSide <= 0) return null;
      final scale = _maxThumbnailDimension / longestSide;
      final renderWidth = math.max(1, (page.width * scale).round());
      final renderHeight = math.max(1, (page.height * scale).round());
      final rendered = await page.render(
        fullWidth: renderWidth.toDouble(),
        fullHeight: renderHeight.toDouble(),
      );
      if (rendered == null) return null;
      try {
        final image = await rendered.createImage();
        try {
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          if (data == null || data.lengthInBytes > _maxThumbnailEncodedBytes) {
            return null;
          }
          return data.buffer.asUint8List(
            data.offsetInBytes,
            data.lengthInBytes,
          );
        } finally {
          image.dispose();
        }
      } finally {
        rendered.dispose();
      }
    } finally {
      await document.dispose();
    }
  }
}

@visibleForTesting
bool thumbnailDimensionsWithinBudget(int width, int height) =>
    width > 0 && height > 0 && width <= _maxThumbnailImagePixels ~/ height;

@visibleForTesting
bool thumbnailSourceBytesWithinBudget(int byteCount) =>
    byteCount >= 0 && byteCount <= _maxThumbnailSourceBytes;

@visibleForTesting
Future<Uint8List?> decodeThumbnailImage(Uint8List bytes) async {
  if (bytes.isEmpty || bytes.lengthInBytes > _maxThumbnailSourceBytes) {
    return null;
  }

  ui.ImmutableBuffer? buffer;
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? frameImage;
  try {
    // The engine codec downsamples during native decode. Keep it on the root
    // isolate: its worker-isolate probe segfaulted on Flutter 3.47.8 Android.
    buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    final width = descriptor.width;
    final height = descriptor.height;
    if (!thumbnailDimensionsWithinBudget(width, height)) return null;

    final targetWidth = width >= height && width > _maxThumbnailDimension
        ? _maxThumbnailDimension
        : null;
    final targetHeight = height > width && height > _maxThumbnailDimension
        ? _maxThumbnailDimension
        : null;
    codec = await descriptor.instantiateCodec(
      targetWidth: targetWidth,
      targetHeight: targetHeight,
    );
    final frame = await codec.getNextFrame();
    frameImage = frame.image;
    if (frameImage.width > _maxThumbnailDimension ||
        frameImage.height > _maxThumbnailDimension) {
      return null;
    }

    final data = await frameImage.toByteData(format: ui.ImageByteFormat.png);
    if (data == null || data.lengthInBytes > _maxThumbnailEncodedBytes) {
      return null;
    }
    return Uint8List.fromList(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
  } on Object {
    // Unsupported or malformed formats use the file-type icon; opening the
    // original document remains available through the normal file flow.
    return null;
  } finally {
    frameImage?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer?.dispose();
  }
}

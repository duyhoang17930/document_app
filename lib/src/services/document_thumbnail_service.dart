import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:pdfrx/pdfrx.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';

import 'local_document_library.dart';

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
        '${location.path}:${item.sizeBytes}:${item.modifiedAt.microsecondsSinceEpoch}:grid-v3';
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
      if (item.type != DocumentFileType.pdf) {
        final preview = await compute(_officePreview, (bytes, item.type));
        if (preview.$1 != null) return await decodeThumbnailImage(preview.$1!);
        if (preview.$2.isEmpty) return null;
        return await _textPreview(preview.$2);
      }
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
            if (data == null ||
                data.lengthInBytes > _maxThumbnailEncodedBytes) {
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
    } catch (_) {
      // Locked, unavailable or unsupported documents use the bundled placeholder.
      return null;
    }
  }

  // When Office did not embed a thumbnail, show a content excerpt rather than
  // pretending a text-to-PDF conversion reproduces the document's layout.
  Future<Uint8List?> _textPreview(String text) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawColor(const ui.Color(0xffffffff), ui.BlendMode.src);
    final builder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(fontSize: 12, maxLines: 12, ellipsis: '…'),
          )
          ..pushStyle(ui.TextStyle(color: const ui.Color(0xff263238)))
          ..addText(text);
    final paragraph = builder.build()
      ..layout(const ui.ParagraphConstraints(width: 128));
    canvas.drawParagraph(paragraph, const ui.Offset(8, 8));
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(144, 192);
      try {
        return (await image.toByteData(
          format: ui.ImageByteFormat.png,
        ))?.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
      paragraph.dispose();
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

(Uint8List?, String) _officePreview((Uint8List, DocumentFileType) input) {
  final package = OoxmlPackage.open(input.$1);
  for (final name in package.partNames) {
    if (RegExp(
      r'^docProps/thumbnail\.(png|jpe?g)$',
      caseSensitive: false,
    ).hasMatch(name)) {
      return (package.partBytes(name), '');
    }
  }
  String text;
  switch (input.$2) {
    case DocumentFileType.docx:
      text = DocxDocument(package).plainText;
    case DocumentFileType.xlsx:
      final sheet = SpreadsheetDocument(package);
      text = [
        for (var row = 1; row <= 10; row++)
          [
            for (final column in ['A', 'B', 'C', 'D'])
              sheet.readCell('$column$row').value ?? '',
          ].join('  '),
      ].join('\n');
    case DocumentFileType.pptx:
      final slides = PresentationDocument(package);
      text = slides.slidePartNames.isEmpty
          ? ''
          : slides.readSlideText(slides.slidePartNames.first);
    default:
      return (null, '');
  }
  text = text.trim();
  return (null, text.length > 600 ? text.substring(0, 600) : text);
}

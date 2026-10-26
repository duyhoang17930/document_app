import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:pdfrx/pdfrx.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as image;
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';

/// Bounded, serialized thumbnail work prevents a library grid from opening
/// every document at once. Metadata changes produce a new cache entry.
class DocumentThumbnailService {
  static final instance = DocumentThumbnailService();
  final _cache = <String, Future<Uint8List?>>{};
  Future<void> _pending = Future.value();

  Future<Uint8List?> load(FileItem item) {
    final location = item.location;
    if (location is! SandboxLocation) return Future.value();
    final key =
        '${location.path}:${item.sizeBytes}:${item.modifiedAt.microsecondsSinceEpoch}:grid-v2';
    final cached = _cache[key];
    if (cached != null) return cached;
    if (_cache.length >= 64) _cache.remove(_cache.keys.first);
    final future = _pending.then((_) => _render(item, location.path));
    _pending = future.then((_) {});
    return _cache[key] = future;
  }

  Future<Uint8List?> _render(FileItem item, String path) async {
    try {
      final bytes = await File(path).readAsBytes();
      if (item.type == DocumentFileType.image) {
        return await compute(_boundedImagePreview, bytes);
      }
      if (item.type != DocumentFileType.pdf) {
        final preview = await compute(_officePreview, (bytes, item.type));
        if (preview.$1 != null) return preview.$1;
        if (preview.$2.isEmpty) return null;
        return await _textPreview(preview.$2);
      }
      final document = await PdfDocument.openData(bytes);
      try {
        if (document.pages.isEmpty) return null;
        final rendered = await document.pages.first.render(fullWidth: 288);
        if (rendered == null) return null;
        try {
          final image = await rendered.createImage();
          try {
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            return data?.buffer.asUint8List();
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

Uint8List? _boundedImagePreview(Uint8List bytes) {
  final decoded = image.decodeImage(bytes);
  if (decoded == null) return null;
  const maxDimension = 288;
  final longest = math.max(decoded.width, decoded.height);
  final preview = longest > maxDimension
      ? image.copyResize(
          decoded,
          width: math.max(1, (decoded.width * maxDimension / longest).round()),
          height: math.max(
            1,
            (decoded.height * maxDimension / longest).round(),
          ),
        )
      : decoded;
  return Uint8List.fromList(image.encodePng(preview));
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

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:document_app/engines/docx/src/word_image_data.dart';
import 'package:document_app/engines/scan/engine_scan.dart';

import 'word_dimensions_dialog.dart';

typedef WordImagePicker = Future<Uint8List?> Function(bool camera);

class WordMediaActions {
  const WordMediaActions({
    required this.context,
    required this.edit,
    this.native,
    this.web,
    this.pickImage = pickWordImage,
    this.isCurrent = _alwaysCurrent,
  });
  final bool Function() isCurrent;
  static bool _alwaysCurrent() => true;
  final BuildContext context;
  final DocxDocument? native;
  final OfflineWordController? web;
  final void Function(VoidCallback change) edit;
  final WordImagePicker pickImage;

  Future<void> image({bool camera = false, bool replace = false}) async {
    await web?.preserveSelection();
    try {
      final bytes = await pickImage(camera);
      if (!context.mounted || !isCurrent() || bytes == null) return;
      final data = await compute(prepareWordImage, bytes);
      if (!context.mounted || !isCurrent()) return;
      if (web != null) {
        await _run(replace ? 'replaceImage' : 'insertImage', {
          'src': 'data:image/png;base64,${base64Encode(data.bytes)}',
          'width': data.width,
          'height': data.height,
        });
      } else if (native != null) {
        edit(
          () => replace
              ? native!.replaceSelectedImage(data.bytes)
              : native!.insertImage(data.bytes, data.width, data.height),
        );
      }
    } finally {
      web?.clearPreservedSelection();
    }
  }

  Future<void> resizeImage() async {
    await web?.preserveSelection();
    try {
      if (!context.mounted) return;
      final selected = native?.selectedImage;
      final size = await WordDimensionsDialog.show(
        context,
        image: true,
        first: selected?.width ?? web?.imageWidth ?? 100,
        second: selected?.height ?? web?.imageHeight ?? 100,
      );
      if (!context.mounted || !isCurrent() || size == null) return;
      if (web != null) {
        await _run('resizeImage', {'width': size.$1, 'height': size.$2});
      } else {
        edit(() => native!.resizeSelectedImage(size.$1, size.$2));
      }
    } finally {
      web?.clearPreservedSelection();
    }
  }

  Future<void> insertTable() async {
    await web?.preserveSelection();
    try {
      if (!context.mounted) return;
      final size = await WordDimensionsDialog.show(context);
      if (!context.mounted || !isCurrent() || size == null) return;
      if (web != null) {
        await _run('insertTable', {
          'rows': size.$1.toInt(),
          'columns': size.$2.toInt(),
        });
      } else {
        edit(() => native!.insertTable(size.$1.toInt(), size.$2.toInt()));
      }
    } finally {
      web?.clearPreservedSelection();
    }
  }

  Future<void> tableAction(String action) async {
    if (!isCurrent()) return;
    if (web != null) {
      await _run(action);
    } else {
      edit(() => native!.tableAction(action));
    }
  }

  Future<void> _run(
    String action, [
    Map<String, Object?> payload = const {},
  ]) async {
    if (!isCurrent()) return;
    if (!await web!.mediaAction(action, payload)) {
      throw StateError('Invalid selection.');
    }
  }
}

Future<Uint8List?> pickWordImage(bool camera) async {
  if (camera) {
    final pages = await CunningScannerService(
      iosScannerOptions: IosScannerOptions(
        imageFormat: IosImageFormat.jpg,
        jpgCompressionQuality: 0.9,
      ),
    ).scan(maxPages: 1);
    if (pages.isEmpty) return null;
    try {
      final path = pages.first.path;
      final file = path.startsWith('file:')
          ? File.fromUri(Uri.parse(path))
          : File(path);
      return await _readWordCameraImage(file);
    } finally {
      await CunningScannerService.disposePages(pages);
    }
  }
  final result = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['png', 'jpg', 'jpeg', 'webp', 'bmp'],
    withReadStream: true,
  );
  if (result == null) return null;
  final file = result.files.single;
  if (file.size > 20 * 1024 * 1024) {
    throw const FormatException('Image too large.');
  }
  final stream = file.readStream;
  if (stream != null) {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      if (builder.length + chunk.length > 20 * 1024 * 1024) {
        throw const FormatException('Image too large.');
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }
  if (file.bytes != null) return file.bytes;
  final source = File(file.path!);
  if (await source.length() > 20 * 1024 * 1024) {
    throw const FormatException('Image too large.');
  }
  return source.readAsBytes();
}

Future<Uint8List> _readWordCameraImage(File file) async {
  // Camera/scanner output can exceed the imported-image pixel limit (or the
  // PNG byte limit). Decode at document resolution before the shared validator
  // and before sending base64 through the WebView bridge.
  if (await file.length() > 64 * 1024 * 1024) {
    throw const FormatException('Image too large.');
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(
    await file.readAsBytes(),
  );
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (width, height) {
      const maxSide = 2048;
      if (width <= maxSide && height <= maxSide) {
        return const ui.TargetImageSize();
      }
      return width >= height
          ? const ui.TargetImageSize(width: maxSide)
          : const ui.TargetImageSize(height: maxSide);
    },
  );
  try {
    final frame = await codec.getNextFrame();
    try {
      final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) throw const FormatException('Invalid camera image.');
      return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
    } finally {
      frame.image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

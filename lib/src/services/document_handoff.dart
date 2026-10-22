import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

/// Original bytes and names are retained; sharing never converts a document.
class DocumentHandoff {
  static Rect origin(BuildContext context) {
    final box = context.findRenderObject();
    return box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : const Rect.fromLTWH(0, 0, 1, 1);
  }

  static Future<void> share(
    BuildContext context,
    Uint8List bytes,
    String name,
  ) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes)],
        fileNameOverrides: [name],
        sharePositionOrigin: origin(context),
      ),
    );
  }

  static Future<void> export(Uint8List bytes, String name) async {
    final path = await FilePicker.saveFile(fileName: name, bytes: bytes);
    if (path != null && !Platform.isAndroid && !Platform.isIOS) {
      await File(path).writeAsBytes(bytes, flush: true);
    }
  }

  static Future<void> shareLink(BuildContext context, String url) async {
    await SharePlus.instance.share(
      ShareParams(text: url, sharePositionOrigin: origin(context)),
    );
  }

  static Future<void> shareText(BuildContext context, String text) async {
    await SharePlus.instance.share(
      ShareParams(text: text, sharePositionOrigin: origin(context)),
    );
  }
}

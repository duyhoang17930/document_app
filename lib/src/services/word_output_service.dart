import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:document_app/engines/docx/src/docx_file_store.dart';

enum WordOutputAction { download, share }

/// Receives a complete, captured DOCX. Never reads the source file or marks it
/// saved. Mobile sharing grants read access to one validated exported copy.
class WordOutputService {
  const WordOutputService();
  static const channel = MethodChannel('document_app/word_output');
  Future<bool> deliver({
    required WordOutputAction action,
    required Uint8List bytes,
    required String name,
    required DocxFileStore store,
  }) async {
    final exported = await store.export(bytes);
    final file = File.fromUri(exported);
    if (action == WordOutputAction.share &&
        (Platform.isAndroid || Platform.isIOS)) {
      await channel.invokeMethod<void>('share', {
        'path': file.path,
        'name': name,
      });
      // A receiving Android app may read the granted URI after the chooser
      // returns. Retain this cache copy; the OS can reclaim it later.
      return true;
    }
    try {
      return await FilePicker.saveFile(
            fileName: name,
            type: FileType.custom,
            allowedExtensions: ['docx'],
            bytes: await file.readAsBytes(),
          ) !=
          null;
    } finally {
      try {
        await file.parent.delete(recursive: true);
      } on FileSystemException {
        // A cache cleanup failure must not turn a completed download into a failure.
      }
    }
  }
}

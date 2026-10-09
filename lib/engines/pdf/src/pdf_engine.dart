import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import 'package:document_app/core/document_app_core.dart';

class PdfSource {
  const PdfSource(this.path);

  final String path;
}

final class PdfEngine implements DocumentEngine<PdfSource> {
  const PdfEngine();

  @override
  DocumentFileType get fileType => DocumentFileType.pdf;

  @override
  Future<PdfSource> open(Uri source, {String? password}) async {
    if (source.scheme != 'file') {
      throw const UnsupportedFileFailure('non-file PDF source');
    }
    return PdfSource(source.toFilePath());
  }

  @override
  Widget buildViewer(PdfSource model) => PdfEditorViewer(path: model.path);

  @override
  void perform(EditCommand command, PdfSource model) {
    throw const UnsupportedFileFailure('PDF mutation is not enabled');
  }

  @override
  Future<void> save(PdfSource model, Uri target) {
    throw const UnsupportedFileFailure(
      'PDF save requires a validated mutation adapter',
    );
  }

  @override
  Future<Uri> export(PdfSource model, String format) {
    throw const UnsupportedFileFailure('PDF export format is not enabled');
  }
}

class PdfEditorViewer extends StatefulWidget {
  const PdfEditorViewer({required this.path, super.key});

  final String path;

  @override
  State<PdfEditorViewer> createState() => _PdfEditorViewerState();
}

class _PdfEditorViewerState extends State<PdfEditorViewer> {
  Future<String?> _requestPassword() async {
    final controller = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Enter PDF password'),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: true,
          decoration: const InputDecoration(hintText: 'Password'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Unlock'),
          ),
        ],
      ),
    );
    controller.dispose();
    return password;
  }

  @override
  Widget build(BuildContext context) {
    return PdfViewer.file(
      widget.path,
      passwordProvider: _requestPassword,
      firstAttemptByEmptyPassword: true,
    );
  }
}

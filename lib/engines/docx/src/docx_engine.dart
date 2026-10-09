import 'dart:io';

import 'package:flutter/material.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';

import 'docx_document.dart';

final class DocxEngine implements DocumentEngine<DocxDocument> {
  const DocxEngine();

  @override
  DocumentFileType get fileType => DocumentFileType.docx;

  @override
  Future<DocxDocument> open(Uri source, {String? password}) async {
    if (source.scheme != 'file') {
      throw const UnsupportedFileFailure('non-file DOCX source');
    }
    final bytes = await File(source.toFilePath()).readAsBytes();
    return DocxDocument(OoxmlPackage.open(bytes));
  }

  @override
  Widget buildViewer(DocxDocument model) => WordEditorSurface(document: model);

  @override
  void perform(EditCommand command, DocxDocument model) => command.apply();

  @override
  Future<void> save(DocxDocument model, Uri target) async {
    if (target.scheme != 'file') {
      throw const UnsupportedFileFailure('non-file DOCX target');
    }
    await File(
      target.toFilePath(),
    ).writeAsBytes(model.package.encode(), flush: true);
  }

  @override
  Future<Uri> export(DocxDocument model, String format) {
    if (format.toLowerCase() != 'docx') {
      throw UnsupportedFileFailure(format);
    }
    throw const UnsupportedFileFailure('DOCX export requires a target URI');
  }
}

class WordEditorSurface extends StatefulWidget {
  const WordEditorSurface({required this.document, this.onEdit, super.key});

  final DocxDocument document;
  final void Function(String before, String after)? onEdit;

  @override
  State<WordEditorSurface> createState() => _WordEditorSurfaceState();
}

class _WordEditorSurfaceState extends State<WordEditorSurface> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.document.plainText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      maxLines: null,
      expands: true,
      textAlignVertical: TextAlignVertical.top,
      decoration: const InputDecoration(border: InputBorder.none),
      style: TextStyle(
        fontWeight: widget.document.isBold ? FontWeight.bold : null,
        fontStyle: widget.document.isItalic ? FontStyle.italic : null,
        decoration: widget.document.isUnderlined
            ? TextDecoration.underline
            : TextDecoration.none,
      ),
      onChanged: (value) {
        final before = widget.document.plainText;
        widget.document.replacePlainText(value);
        widget.onEdit?.call(before, value);
      },
    );
  }
}

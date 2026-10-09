import 'dart:io';

import 'package:flutter/material.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';

import 'presentation_document.dart';

final class PptxEngine implements DocumentEngine<PresentationDocument> {
  const PptxEngine();

  @override
  DocumentFileType get fileType => DocumentFileType.pptx;

  @override
  Future<PresentationDocument> open(Uri source, {String? password}) async {
    if (source.scheme != 'file') {
      throw const UnsupportedFileFailure('non-file PPTX source');
    }
    return PresentationDocument(
      OoxmlPackage.open(await File(source.toFilePath()).readAsBytes()),
    );
  }

  @override
  Widget buildViewer(PresentationDocument model) =>
      SlideCanvas(document: model);

  @override
  void perform(EditCommand command, PresentationDocument model) =>
      command.apply();

  @override
  Future<void> save(PresentationDocument model, Uri target) async {
    if (target.scheme != 'file') {
      throw const UnsupportedFileFailure('non-file PPTX target');
    }
    await File(
      target.toFilePath(),
    ).writeAsBytes(model.package.encode(), flush: true);
  }

  @override
  Future<Uri> export(PresentationDocument model, String format) {
    throw UnsupportedFileFailure(format);
  }
}

class SlideCanvas extends StatelessWidget {
  const SlideCanvas({required this.document, super.key});

  final PresentationDocument document;

  @override
  Widget build(BuildContext context) {
    final slides = document.slideTexts;
    return ListView.separated(
      padding: const EdgeInsets.all(24),
      itemCount: slides.length,
      separatorBuilder: (context, index) => const SizedBox(height: 16),
      itemBuilder: (context, index) => AspectRatio(
        aspectRatio: 16 / 9,
        child: Card(
          child: Center(
            child: Text(
              slides[index],
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
        ),
      ),
    );
  }
}

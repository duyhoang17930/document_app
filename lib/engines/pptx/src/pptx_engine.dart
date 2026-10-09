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

class SlideCanvas extends StatefulWidget {
  const SlideCanvas({required this.document, super.key});

  final PresentationDocument document;

  @override
  State<SlideCanvas> createState() => _SlideCanvasState();
}

class _SlideCanvasState extends State<SlideCanvas> {
  late final Map<String, TextEditingController> _controllers;

  @override
  void initState() {
    super.initState();
    _controllers = {
      for (final part in widget.document.slidePartNames)
        part: TextEditingController(text: widget.document.readSlideText(part)),
    };
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _showShapes() {
    const shapes = [
      'Diamond',
      'Round bubble',
      'Rectangle bubble',
      'Pentagon',
      'Star',
      'Circle',
      'Triangle',
      'Arrow',
      'Double arrow',
      'Text box',
      'Line',
      'Arrow line',
      'Square',
      'Rounded square',
    ];
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => GridView.count(
        padding: const EdgeInsets.all(24),
        crossAxisCount: 4,
        children: [
          for (final shape in shapes)
            InkWell(
              onTap: () {
                Navigator.pop(context);
                final parts = widget.document.slidePartNames;
                if (parts.isEmpty) return;
                final part = parts.first;
                widget.document.insertShapeLabel(part, shape);
                final controller = _controllers[part];
                if (controller == null) return;
                controller.text = widget.document.readSlideText(part);
                controller.selection = TextSelection.collapsed(
                  offset: controller.text.length,
                );
                setState(() {});
                ScaffoldMessenger.of(this.context).showSnackBar(
                  SnackBar(content: Text('$shape inserted on slide 1.')),
                );
              },
              child: Column(
                children: [
                  const Icon(Icons.shape_line_outlined),
                  Text(shape, textAlign: TextAlign.center),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final parts = widget.document.slidePartNames;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          children: [
            const Text('Slides', style: TextStyle(fontWeight: FontWeight.w700)),
            const Spacer(),
            OutlinedButton.icon(
              onPressed: _showShapes,
              icon: const Icon(Icons.category_outlined),
              label: const Text('Insert shape'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        for (final part in parts) ...[
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: TextField(
                  controller: _controllers[part],
                  maxLines: null,
                  expands: true,
                  textAlign: TextAlign.center,
                  textAlignVertical: TextAlignVertical.center,
                  decoration: const InputDecoration(border: InputBorder.none),
                  style: Theme.of(context).textTheme.headlineSmall,
                  onChanged: (value) =>
                      widget.document.replaceSlideText(part, value),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ],
    );
  }
}

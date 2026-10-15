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
    await const AtomicFileWriter().write(
      File(target.toFilePath()),
      model.package.encode(),
    );
  }

  @override
  Future<Uri> export(PresentationDocument model, String format) {
    throw UnsupportedFileFailure(format);
  }
}

class SlideCanvas extends StatefulWidget {
  const SlideCanvas({
    required this.document,
    this.onEdit,
    this.onSelectionChanged,
    super.key,
  });

  final PresentationDocument document;
  final void Function(PresentationSnapshot before, PresentationSnapshot after)?
  onEdit;
  final ValueChanged<String>? onSelectionChanged;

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
                final before = widget.document.snapshot();
                widget.document.insertShape(part, shape);
                final after = widget.document.snapshot();
                widget.onEdit?.call(before, after);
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

  void _replaceText(String part, String value) {
    final before = widget.document.snapshot();
    widget.document.replaceSlideText(part, value);
    final after = widget.document.snapshot();
    widget.onEdit?.call(before, after);
  }

  TextStyle? _textStyle(BuildContext context, String part) {
    final style = widget.document.textStyleFor(part);
    return Theme.of(context).textTheme.headlineSmall?.copyWith(
      fontWeight: style.bold ? FontWeight.bold : null,
      fontStyle: style.italic ? FontStyle.italic : null,
      decoration: TextDecoration.combine([
        if (style.underline) TextDecoration.underline,
        if (style.strikeThrough) TextDecoration.lineThrough,
      ]),
    );
  }

  BoxDecoration _slideDecoration(String part) {
    final format = widget.document.slideFormatFor(part);
    final background = switch (format.background) {
      'blue' => Colors.blue.shade50,
      'yellow' => Colors.amber.shade50,
      'green' => Colors.green.shade50,
      _ => Theme.of(context).colorScheme.surface,
    };
    return BoxDecoration(
      color: background,
      border: format.border
          ? Border.all(color: Theme.of(context).colorScheme.primary, width: 2)
          : null,
      borderRadius: BorderRadius.circular(12),
    );
  }

  Widget _slideContent(String part) {
    final images = widget.document.imageBytes(part);
    return Stack(
      children: [
        Positioned.fill(
          child: TextField(
            controller: _controllers[part],
            maxLines: null,
            expands: true,
            textAlign: TextAlign.center,
            textAlignVertical: TextAlignVertical.center,
            decoration: const InputDecoration(border: InputBorder.none),
            style: _textStyle(context, part),
            onTap: () => widget.onSelectionChanged?.call(part),
            onChanged: (value) => _replaceText(part, value),
          ),
        ),
        for (var index = 0; index < images.length && index < 3; index++)
          Positioned(
            right: 12 + index * 92,
            bottom: 12,
            width: 80,
            height: 56,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.black12),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(images[index], fit: BoxFit.cover),
              ),
            ),
          ),
      ],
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
              clipBehavior: Clip.antiAlias,
              child: DecoratedBox(
                decoration: _slideDecoration(part),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: _slideContent(part),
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

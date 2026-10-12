import 'dart:io';

import 'package:xml/xml.dart';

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
    await const AtomicFileWriter().write(
      File(target.toFilePath()),
      model.package.encode(),
    );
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
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final xml = widget.document.xml;
    final paragraphs = xml.descendants
        .whereType<XmlElement>()
        .where((node) => node.name.local == 'p')
        .toList();
    final body = xml.descendants.whereType<XmlElement>().firstWhere(
      (node) => node.name.local == 'body',
    );

    Widget block(XmlElement element) {
      if (element.name.local == 'p') {
        final index = paragraphs.indexOf(element);
        return _ParagraphEditor(
          key: ValueKey(index),
          paragraph: element,
          onChanged: (value) {
            final before = widget.document.documentXml;
            widget.document.replaceParagraphText(index, value);
            widget.onEdit?.call(before, widget.document.documentXml);
          },
        );
      }
      if (element.name.local == 'tbl') {
        final rows = element.childElements
            .where((node) => node.name.local == 'tr')
            .toList();
        final grid = element.childElements
            .where((node) => node.name.local == 'tblGrid')
            .firstOrNull;
        final widths =
            grid?.childElements
                .map(
                  (node) =>
                      double.tryParse(_attribute(node, 'w') ?? '') ?? 1440,
                )
                .toList() ??
            <double>[];
        var count = widths.length;
        for (final row in rows) {
          var columns = 0;
          for (final cell in row.childElements.where(
            (node) => node.name.local == 'tc',
          )) {
            columns += _span(cell);
          }
          if (columns > count) count = columns;
        }
        if (count == 0) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rows.map((row) {
              var column = 0;
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: row.childElements
                      .where((node) => node.name.local == 'tc')
                      .map((cell) {
                        final span = _span(cell);
                        var weight = 0.0;
                        for (var i = column; i < column + span; i++) {
                          weight += i < widths.length ? widths[i] : 1440;
                        }
                        column += span;
                        return Expanded(
                          flex: weight.round().clamp(1, 1000000),
                          child: Container(
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.grey.shade400),
                            ),
                            padding: const EdgeInsets.all(6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: cell.childElements.map(block).toList(),
                            ),
                          ),
                        );
                      })
                      .toList(),
                ),
              );
            }).toList(),
          ),
        );
      }
      // Content controls may contain paragraphs and tables too.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: element.childElements.map(block).toList(),
      );
    }

    return SingleChildScrollView(
      controller: _scrollController,
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: body.childElements.map(block).toList(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String? _attribute(XmlElement node, String name) => node.attributes
    .where((attribute) => attribute.name.local == name)
    .firstOrNull
    ?.value;

int _span(XmlElement cell) {
  final properties = cell.childElements
      .where((node) => node.name.local == 'tcPr')
      .firstOrNull;
  final span = properties?.childElements
      .where((node) => node.name.local == 'gridSpan')
      .firstOrNull;
  return (int.tryParse(span == null ? '' : _attribute(span, 'val') ?? '') ?? 1)
      .clamp(1, 1000);
}

class _ParagraphEditor extends StatefulWidget {
  const _ParagraphEditor({
    super.key,
    required this.paragraph,
    required this.onChanged,
  });
  final XmlElement paragraph;
  final ValueChanged<String> onChanged;

  @override
  State<_ParagraphEditor> createState() => _ParagraphEditorState();
}

class _ParagraphEditorState extends State<_ParagraphEditor> {
  late final _StyledParagraphController controller;

  @override
  void initState() {
    super.initState();
    controller = _StyledParagraphController(widget.paragraph);
  }

  @override
  void didUpdateWidget(covariant _ParagraphEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    controller.paragraph = widget.paragraph;
    final text = DocxDocument.paragraphText(widget.paragraph);
    if (controller.text != text) {
      controller.value = TextEditingValue(
        text: text,
        // External changes (undo/redo) must not always move the caret to
        // the paragraph's end, which can also trigger a scroll reveal.
        selection: controller.selection.isValid
            ? TextSelection(
                baseOffset: controller.selection.baseOffset.clamp(0, text.length),
                extentOffset: controller.selection.extentOffset.clamp(0, text.length),
                affinity: controller.selection.affinity,
                isDirectional: controller.selection.isDirectional,
              )
            : TextSelection.collapsed(offset: text.length),
      );
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final properties = widget.paragraph.childElements
        .where((node) => node.name.local == 'pPr')
        .firstOrNull;
    final alignment = properties?.childElements
        .where((node) => node.name.local == 'jc')
        .firstOrNull;
    return TextField(
      controller: controller,
      minLines: 1,
      maxLines: null,
      keyboardType: TextInputType.multiline,
      textInputAction: TextInputAction.newline,
      textAlign: switch (alignment == null
          ? null
          : _attribute(alignment, 'val')) {
        'center' => TextAlign.center,
        'right' || 'end' => TextAlign.right,
        'both' => TextAlign.justify,
        _ => TextAlign.left,
      },
      style: const TextStyle(fontSize: 16, color: Colors.black),
      decoration: const InputDecoration(
        isDense: true,
        border: InputBorder.none,
        contentPadding: EdgeInsets.symmetric(vertical: 4),
      ),
      onChanged: widget.onChanged,
    );
  }
}

class _StyledParagraphController extends TextEditingController {
  _StyledParagraphController(this.paragraph)
    : super(text: DocxDocument.paragraphText(paragraph));

  XmlElement paragraph;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    // During IME composition keep the editing value intact.
    if (text != DocxDocument.paragraphText(paragraph) ||
        (withComposing &&
            value.composing.isValid &&
            !value.composing.isCollapsed)) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final spans = <InlineSpan>[];
    for (final node in paragraph.descendants.whereType<XmlElement>()) {
      final content = switch (node.name.local) {
        't' => node.innerText,
        'tab' => '\t',
        'br' || 'cr' => '\n',
        _ => null,
      };
      if (content == null) continue;
      final run = node.ancestors
          .whereType<XmlElement>()
          .where((node) => node.name.local == 'r')
          .firstOrNull;
      final properties = run?.childElements
          .where((node) => node.name.local == 'rPr')
          .firstOrNull;
      XmlElement? property(String name) => properties?.childElements
          .where((node) => node.name.local == name)
          .firstOrNull;
      bool enabled(String name) {
        final node = property(name);
        return node != null &&
            !const [
              '0',
              'false',
              'off',
              'none',
            ].contains(_attribute(node, 'val'));
      }

      final size = double.tryParse(
        property('sz') == null ? '' : _attribute(property('sz')!, 'val') ?? '',
      );
      final colorValue = property('color') == null
          ? null
          : _attribute(property('color')!, 'val');
      final rgb = colorValue == null || colorValue.length != 6
          ? null
          : int.tryParse(colorValue, radix: 16);
      spans.add(
        TextSpan(
          text: content,
          style: TextStyle(
            fontWeight: enabled('b') ? FontWeight.bold : FontWeight.normal,
            fontStyle: enabled('i') ? FontStyle.italic : FontStyle.normal,
            decoration: TextDecoration.combine([
              if (enabled('u')) TextDecoration.underline,
              if (enabled('strike')) TextDecoration.lineThrough,
            ]),
            fontSize: size == null ? null : size / 2,
            color: rgb == null ? null : Color(0xff000000 | rgb),
          ),
        ),
      );
    }
    return TextSpan(style: style, children: spans);
  }
}

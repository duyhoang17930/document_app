import 'package:xml/xml.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/foundation.dart';

import 'package:document_app/core/document_app_core.dart';

import 'docx_document.dart';
import 'docx_file_store.dart';
import 'docx_validation.dart';
import 'word_colors.dart';
import 'word_document_image.dart';
import 'drawing/docx_drawing_codec.dart';
import 'drawing/word_drawing_model.dart';
import 'drawing/word_drawing_layer.dart';

final class DocxEngine implements DocumentEngine<DocxDocument> {
  const DocxEngine({this.store = const DocxFileStore()});

  final DocxFileStore store;

  @override
  DocumentFileType get fileType => DocumentFileType.docx;

  @override
  Future<DocxDocument> open(Uri source, {String? password}) async {
    if (source.scheme != 'file') {
      throw const UnsupportedFileFailure('non-file DOCX source');
    }
    final bytes = await store.read(source);
    return DocxDocument(await compute(validatedDocxPackage, bytes));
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
    final bytes = await store.snapshot(model.package);
    await store.write(target, bytes);
  }

  @override
  Future<Uri> export(DocxDocument model, String format) async {
    if (format.toLowerCase() != 'docx') {
      throw UnsupportedFileFailure(format);
    }
    return store.export(await store.snapshot(model.package));
  }
}

class WordEditorSurface extends StatefulWidget {
  const WordEditorSurface({
    required this.document,
    this.onEdit,
    this.onSelectionChanged,
    this.onDrawingLayout,
    this.drawingModel,
    this.onDrawingObjectMove,
    this.onInsertPageBreak,
    this.readOnly = false,
    super.key,
  });

  final bool readOnly;
  final VoidCallback? onInsertPageBreak;
  final DocxDocument document;
  final void Function(String before, String after)? onEdit;
  final VoidCallback? onSelectionChanged;
  final ValueChanged<List<WordDrawingAnchor>>? onDrawingLayout;
  final WordDrawingModel? drawingModel;
  final void Function(String id, Offset delta)? onDrawingObjectMove;

  @override
  State<WordEditorSurface> createState() => WordEditorSurfaceState();
}

class WordEditorSurfaceState extends State<WordEditorSurface> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _surfaceKey = GlobalKey();
  final GlobalKey _contentKey = GlobalKey();
  final Map<String, GlobalKey> _paragraphKeys = {};
  bool _layoutQueued = false;
  List<WordDrawingAnchor> _documentDrawingAnchors = [];

  List<XmlElement> get _paragraphs => widget.document.xml.descendants
      .whereType<XmlElement>()
      .where(DocxDocument.isWordParagraph)
      .toList();

  List<(int, int)> _pageStarts(List<XmlElement> paragraphs) {
    if (paragraphs.isEmpty) return const [(0, 0)];
    final starts = <(int, int)>[(0, 0)];
    for (var i = 0; i < paragraphs.length; i++) {
      final p = paragraphs[i];
      final pPr = p.childElements
          .where((e) => DocxDocument.isWordElement(e, 'pPr'))
          .firstOrNull;
      final hasPageBreakBefore =
          pPr?.childElements.any(
            (e) =>
                DocxDocument.isWordElement(e, 'pageBreakBefore') &&
                !const ['0', 'false', 'off'].contains(_attribute(e, 'val')),
          ) ??
          false;
      if (hasPageBreakBefore && i > 0 && starts.last != (i, 0)) {
        starts.add((i, 0));
      }
      var offset = 0;
      for (final node in DocxDocument.paragraphContent(p)) {
        offset += node.name.local == 't' ? node.innerText.length : 1;
        if (DocxDocument.isWordElement(node, 'br') &&
            _attribute(node, 'type') == 'page') {
          starts.add((i, offset));
        }
      }
      final sectPr = pPr?.childElements
          .where((e) => DocxDocument.isWordElement(e, 'sectPr'))
          .firstOrNull;
      final sectType = sectPr?.childElements
          .where((e) => DocxDocument.isWordElement(e, 'type'))
          .firstOrNull;
      final hasSectionPageBreak =
          sectPr != null &&
          (sectType == null || _attribute(sectType, 'val') != 'continuous');
      if (hasSectionPageBreak &&
          i + 1 < paragraphs.length &&
          starts.last != (i + 1, 0)) {
        starts.add((i + 1, 0));
      }
    }
    return starts;
  }

  ({int currentPage, int pageCount}) getPageInfo() {
    final paragraphs = _paragraphs;
    final starts = _pageStarts(paragraphs);
    if (starts.length > 1) {
      final selected = widget.document.selectedParagraphIndex.clamp(
        0,
        paragraphs.isEmpty ? 0 : paragraphs.length - 1,
      );
      var current = 1;
      for (var i = 0; i < starts.length; i++) {
        if (starts[i].$1 < selected ||
            (starts[i].$1 == selected &&
                starts[i].$2 <= widget.document.selectionRange.$2)) {
          current = i + 1;
        } else {
          break;
        }
      }
      return (currentPage: current, pageCount: starts.length);
    }
    if (_scrollController.hasClients) {
      final pos = _scrollController.position;
      if (pos.hasViewportDimension &&
          pos.viewportDimension > 0 &&
          pos.hasContentDimensions) {
        final total =
            ((pos.maxScrollExtent + pos.viewportDimension) /
                    pos.viewportDimension)
                .ceil()
                .clamp(1, 10000);
        final current = ((pos.pixels / pos.viewportDimension).floor() + 1)
            .clamp(1, total);
        return (currentPage: current, pageCount: total);
      }
    }
    return const (currentPage: 1, pageCount: 1);
  }

  Future<bool> goToPage(int pageNumber) async {
    final paragraphs = _paragraphs;
    final starts = _pageStarts(paragraphs);
    final info = getPageInfo();
    if (pageNumber < 1 || pageNumber > info.pageCount) return false;
    if (starts.length > 1 && pageNumber <= starts.length) {
      final (targetIndex, targetOffset) = starts[pageNumber - 1];
      widget.document.selectedImageId = null;
      widget.document.selectText(targetIndex, targetOffset, targetOffset);
      if (mounted) setState(() {});
      widget.onSelectionChanged?.call();
      final element = paragraphs[targetIndex];
      final key = _paragraphKeys[drawingParagraphId(element, targetIndex)];
      final ctx = key?.currentContext;
      if (ctx != null && ctx.mounted) {
        await Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: 0.0,
        );
      }
      _queueDrawingLayout();
      return true;
    }
    if (_scrollController.hasClients) {
      final pos = _scrollController.position;
      final targetOffset = info.pageCount <= 1
          ? 0.0
          : ((pageNumber - 1) * pos.viewportDimension).clamp(
              0.0,
              pos.maxScrollExtent,
            );
      await _scrollController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
      _queueDrawingLayout();
      return true;
    }
    return pageNumber == 1;
  }

  Future<({int count, int index})> findText(String query, int index) async {
    if (query.isEmpty || query.length > 256) return (count: 0, index: -1);
    final hits = <(int, int)>[];
    final paragraphs = _paragraphs;
    for (var i = 0; i < paragraphs.length; i++) {
      final text = DocxDocument.paragraphText(paragraphs[i]).toLowerCase();
      final needle = query.toLowerCase();
      for (
        var at = text.indexOf(needle);
        at >= 0;
        at = text.indexOf(needle, at + needle.length)
      ) {
        hits.add((i, at));
      }
    }
    if (hits.isEmpty) return (count: 0, index: -1);
    final selected = index % hits.length;
    final hit = hits[selected];
    widget.document.selectText(hit.$1, hit.$2, hit.$2 + query.length);
    setState(() {});
    widget.onSelectionChanged?.call();
    await revealReviewSelection();
    return (count: hits.length, index: selected);
  }

  bool get isComposing {
    var composing = false;
    void visit(Element element) {
      if (element is StatefulElement &&
          element.state is _ParagraphEditorState) {
        final state = element.state as _ParagraphEditorState;
        final range = state.controller.value.composing;
        if (state._focusNode.hasFocus && range.isValid && !range.isCollapsed) {
          composing = true;
        }
      }
      element.visitChildElements(visit);
    }

    context.visitChildElements(visit);
    return composing;
  }

  void _insertPageBreak() {
    if (widget.readOnly) return;
    if (isComposing) return;
    if (widget.onInsertPageBreak != null) {
      widget.onInsertPageBreak!();
      return;
    }
    final before = widget.document.documentXml;
    widget.document.insertPageBreak();
    widget.onEdit?.call(before, widget.document.documentXml);
    setState(() {});
  }

  Future<void> revealReviewSelection() async {
    final index = widget.document.selectedParagraphIndex;
    final paragraph = _paragraphs.elementAtOrNull(index);
    if (paragraph == null) return;
    final context =
        _paragraphKeys[drawingParagraphId(paragraph, index)]?.currentContext;
    if (context != null && context.mounted) {
      await Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 180),
      );
    }
  }

  void _queueDrawingLayout() {
    if (_layoutQueued) return;
    _layoutQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _layoutQueued = false;
      if (!mounted) return;
      final surface =
          _surfaceKey.currentContext?.findRenderObject() as RenderBox?;
      final content =
          _contentKey.currentContext?.findRenderObject() as RenderBox?;
      if (surface == null || content == null || !content.hasSize) return;
      final section = widget.document.xml.descendants
          .whereType<XmlElement>()
          .where((e) => DocxDocument.isWordElement(e, 'sectPr'))
          .lastOrNull;
      XmlElement? property(String name) => section?.childElements
          .where((e) => DocxDocument.isWordElement(e, name))
          .firstOrNull;
      double value(XmlElement? e, String name, double fallback) =>
          double.tryParse(
            e?.attributes
                    .where((a) => a.name.local == name)
                    .firstOrNull
                    ?.value ??
                '',
          ) ??
          fallback;
      final width =
          (value(property('pgSz'), 'w', 12240) -
              value(property('pgMar'), 'left', 1440) -
              value(property('pgMar'), 'right', 1440)) /
          15;
      final scale = content.size.width / (width > 0 ? width : 624);
      final anchors = <WordDrawingAnchor>[];
      final documentAnchors = <WordDrawingAnchor>[];
      for (final entry in _paragraphKeys.entries) {
        final box =
            entry.value.currentContext?.findRenderObject() as RenderBox?;
        if (box == null || !box.hasSize) continue;
        RenderEditable? editable;
        void findEditable(RenderObject node) {
          if (node is RenderEditable) {
            editable ??= node;
          }
          if (editable == null) node.visitChildren(findEditable);
        }

        findEditable(box);
        final caret = editable?.getLocalRectForCaret(
          const TextPosition(offset: 0),
        );
        final origin = surface.globalToLocal(
          editable != null && caret != null
              ? editable!.localToGlobal(caret.topLeft)
              : box.localToGlobal(Offset.zero),
        );
        // Saved fragment anchors resolve to a caret in the real continuous
        // native layout. This fallback deliberately does not invent pages.
        final positions =
            widget.drawingModel?.strokes
                .where((s) => s.paragraph == entry.key && s.position > 0)
                .map((s) => s.position)
                .toSet() ??
            <int>{};
        for (final position in positions) {
          if (editable == null ||
              position > (editable!.text?.toPlainText().length ?? 0)) {
            continue;
          }
          final caretRect = editable!.getLocalRectForCaret(
            TextPosition(offset: position),
          );
          final global = editable!.localToGlobal(caretRect.topLeft);
          anchors.add(
            WordDrawingAnchor(
              entry.key,
              surface.globalToLocal(global) & box.size,
              scale,
              position: position,
              endPosition: position + 1,
            ),
          );
          documentAnchors.add(
            WordDrawingAnchor(
              entry.key,
              content.globalToLocal(global) & box.size,
              scale,
              position: position,
              endPosition: position + 1,
            ),
          );
        }
        anchors.add(WordDrawingAnchor(entry.key, origin & box.size, scale));
        final localOrigin = content.globalToLocal(
          surface.localToGlobal(origin),
        );
        documentAnchors.add(
          WordDrawingAnchor(entry.key, localOrigin & box.size, scale),
        );
      }
      final previous = _documentDrawingAnchors;
      if (documentAnchors.length != previous.length ||
          documentAnchors.indexed.any(
            (e) =>
                e.$2.id != previous[e.$1].id ||
                e.$2.bounds != previous[e.$1].bounds ||
                e.$2.scale != previous[e.$1].scale,
          )) {
        setState(() => _documentDrawingAnchors = documentAnchors);
      }
      widget.onDrawingLayout?.call(anchors);
    });
  }

  Widget _drawingObject(DocxImage image) {
    final anchor = _documentDrawingAnchors.firstWhere(
      (a) => a.id == image.paragraph,
    );
    return Positioned(
      key: ValueKey('drawing-object-${image.id}'),
      left: anchor.bounds.left + image.left * anchor.scale,
      top: anchor.bounds.top + image.top * anchor.scale,
      child: WordDocumentImage(
        image: image,
        scale: anchor.scale,
        selected: widget.document.selectedImageId == image.id,
        onSelected: () {
          widget.document.selectedImageId = image.id;
          setState(() {});
          widget.onSelectionChanged?.call();
        },
        onMove: widget.readOnly || widget.onDrawingObjectMove == null
            ? null
            : (delta) =>
                  widget.onDrawingObjectMove!(image.id, delta / anchor.scale),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_queueDrawingLayout);
    if (!widget.document.hasTextSelection) {
      widget.document.selectText(widget.document.selectedParagraphIndex, 0, 0);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _queueDrawingLayout();
    final xml = widget.document.xml;
    final paragraphs = xml.descendants
        .whereType<XmlElement>()
        .where(DocxDocument.isWordParagraph)
        .toList();
    final body = xml.descendants.whereType<XmlElement>().firstWhere(
      (node) => DocxDocument.isWordElement(node, 'body'),
    );

    Widget block(XmlElement element) {
      if (!DocxDocument.isWordElement(element)) return const SizedBox.shrink();
      if (DocxDocument.isWordElement(element, 'p')) {
        final index = paragraphs.indexOf(element);
        return Column(
          key: _paragraphKeys.putIfAbsent(
            drawingParagraphId(element, index),
            GlobalKey.new,
          ),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ParagraphEditor(
              key: ValueKey(index),
              paragraph: element,
              readOnly: widget.readOnly,
              onInsertPageBreak: _insertPageBreak,
              onFormat: (action) {
                if (widget.readOnly) return;
                final before = widget.document.documentXml;
                switch (action) {
                  case 'bold':
                    widget.document.toggleBold();
                  case 'italic':
                    widget.document.toggleItalic();
                  case 'underline':
                    widget.document.toggleUnderline();
                  case 'clear':
                    widget.document.clearTextFormatting();
                }
                widget.onEdit?.call(before, widget.document.documentXml);
                widget.onSelectionChanged?.call();
                setState(() {});
              },
              listLabel: widget.document.listLabel(index),
              initialSelection:
                  widget.document.hasTextSelection &&
                      widget.document.selectedParagraphIndex == index
                  ? TextSelection(
                      baseOffset: widget.document.selectionRange.$1,
                      extentOffset: widget.document.selectionRange.$2,
                    )
                  : null,
              onSelection: (selection, keepTyping) {
                if (!selection.isValid) return;
                widget.document.selectText(
                  index,
                  selection.baseOffset,
                  selection.extentOffset,
                  keepTyping: keepTyping,
                );
                widget.onSelectionChanged?.call();
              },
              onFocused: () {
                widget.document.selectedImageId = null;
                widget.document.selectedParagraphIndex = index;
                widget.onSelectionChanged?.call();
              },
              onChanged: (value) {
                if (widget.readOnly) return;
                widget.document.selectedParagraphIndex = index;
                final before = widget.document.documentXml;
                widget.document.replaceParagraphText(index, value);
                widget.onEdit?.call(before, widget.document.documentXml);
                widget.onSelectionChanged?.call();
              },
            ),
            for (final image
                in widget.document
                    .imagesIn(element)
                    .where((image) => !image.isDrawingObject))
              WordDocumentImage(
                image: image,
                selected: widget.document.selectedImageId == image.id,
                onSelected: () {
                  widget.document.selectedParagraphIndex = index;
                  widget.document.selectedImageId = image.id;
                  setState(() {});
                  widget.onSelectionChanged?.call();
                },
              ),
          ],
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

    return LayoutBuilder(
      builder: (context, constraints) {
        _queueDrawingLayout();
        return SingleChildScrollView(
          key: _surfaceKey,
          controller: _scrollController,
          padding: widget.readOnly
              ? const EdgeInsets.fromLTRB(16, 56, 16, 16)
              : const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: Material(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Stack(
                    key: _contentKey,
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight:
                              (constraints.maxHeight -
                                      (widget.readOnly ? 104 : 64))
                                  .clamp(0, double.infinity),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: body.childElements.map(block).toList(),
                        ),
                      ),
                      for (final image in widget.document.images.where(
                        (image) => image.isDrawingObject,
                      ))
                        if (_documentDrawingAnchors.any(
                          (a) => a.id == image.paragraph,
                        ))
                          _drawingObject(image),
                      if (widget.drawingModel != null)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: WordDrawingLayer(
                              model: widget.drawingModel!,
                              anchors: _documentDrawingAnchors,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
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
    this.readOnly = false,
    required this.onChanged,
    this.onFocused,
    this.initialSelection,
    this.listLabel,
    required this.onSelection,
    required this.onInsertPageBreak,
    required this.onFormat,
  });
  final bool readOnly;
  final VoidCallback onInsertPageBreak;
  final ValueChanged<String> onFormat;
  final XmlElement paragraph;
  final ValueChanged<String> onChanged;
  final VoidCallback? onFocused;
  final TextSelection? initialSelection;
  final String? listLabel;
  final void Function(TextSelection selection, bool keepTyping) onSelection;

  @override
  State<_ParagraphEditor> createState() => _ParagraphEditorState();
}

class _ParagraphEditorState extends State<_ParagraphEditor> {
  late final _StyledParagraphController controller;
  late final FocusNode _focusNode;
  bool _updating = false;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(
      onKeyEvent: (_, event) {
        if (widget.readOnly) return KeyEventResult.ignored;
        final keyboard = HardwareKeyboard.instance;
        final composing = controller.value.composing;
        if ((event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.numpadEnter) &&
            (keyboard.isShiftPressed ||
                keyboard.isControlPressed ||
                keyboard.isMetaPressed) &&
            !keyboard.isAltPressed &&
            !(composing.isValid && !composing.isCollapsed)) {
          if (event is KeyDownEvent) {
            widget.onSelection(controller.selection, true);
            widget.onInsertPageBreak();
          }
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
    );
    _focusNode.addListener(() {
      if (_focusNode.hasFocus) {
        widget.onFocused?.call();
        widget.onSelection(controller.selection, false);
      }
    });
    controller = _StyledParagraphController(widget.paragraph);
    if (widget.initialSelection != null) {
      controller.selection = widget.initialSelection!;
    }
    controller.addListener(() {
      if (!_updating &&
          _focusNode.hasFocus &&
          controller.text == DocxDocument.paragraphText(widget.paragraph)) {
        widget.onSelection(controller.selection, false);
      }
    });
  }

  @override
  void didUpdateWidget(covariant _ParagraphEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.readOnly && _focusNode.hasFocus) _focusNode.unfocus();
    _updating = true;
    controller.paragraph = widget.paragraph;
    final text = DocxDocument.paragraphText(widget.paragraph);
    if (controller.text != text) {
      controller.value = TextEditingValue(
        text: text,
        // External changes (undo/redo) must not always move the caret to
        // the paragraph's end, which can also trigger a scroll reveal.
        selection: controller.selection.isValid
            ? TextSelection(
                baseOffset: controller.selection.baseOffset.clamp(
                  0,
                  text.length,
                ),
                extentOffset: controller.selection.extentOffset.clamp(
                  0,
                  text.length,
                ),
                affinity: controller.selection.affinity,
                isDirectional: controller.selection.isDirectional,
              )
            : TextSelection.collapsed(offset: text.length),
      );
    }
    if (widget.initialSelection != null &&
        widget.initialSelection != controller.selection) {
      controller.selection = widget.initialSelection!;
    }
    _updating = false;
  }

  @override
  void dispose() {
    _focusNode.dispose();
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
      readOnly: widget.readOnly,
      canRequestFocus: !widget.readOnly,
      enableInteractiveSelection: !widget.readOnly,
      showCursor: !widget.readOnly,
      keyboardType: widget.readOnly
          ? TextInputType.none
          : TextInputType.multiline,
      focusNode: _focusNode,
      onTap: widget.readOnly
          ? null
          : () {
              widget.onFocused?.call();
              widget.onSelection(controller.selection, false);
            },
      controller: controller,
      contextMenuBuilder: (context, state) => widget.readOnly
          ? AdaptiveTextSelectionToolbar.editableText(editableTextState: state)
          : _WordTextSelectionMenu(editable: state, onFormat: widget.onFormat),
      minLines: 1,
      maxLines: null,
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
      decoration: InputDecoration(
        prefixText: widget.listLabel,
        isDense: true,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        errorBorder: InputBorder.none,
        focusedErrorBorder: InputBorder.none,
        filled: false,
        contentPadding: EdgeInsets.symmetric(vertical: 4),
      ),
      onChanged: (value) {
        if (widget.readOnly) return;
        widget.onChanged(value);
        widget.onSelection(controller.selection, true);
      },
    );
  }
}

class _WordTextSelectionMenu extends StatefulWidget {
  const _WordTextSelectionMenu({
    required this.editable,
    required this.onFormat,
  });
  final EditableTextState editable;
  final ValueChanged<String> onFormat;
  @override
  State<_WordTextSelectionMenu> createState() => _WordTextSelectionMenuState();
}

class _WordTextSelectionMenuState extends State<_WordTextSelectionMenu> {
  bool _formatting = false;
  @override
  Widget build(BuildContext context) {
    final state = widget.editable;
    final anchors = state.contextMenuAnchors;
    final vi = Localizations.localeOf(context).languageCode == 'vi';
    final selected =
        state.textEditingValue.selection.isValid &&
        !state.textEditingValue.selection.isCollapsed;
    final actions = _formatting
        ? <(String, String, VoidCallback?, Color)>[
            ('bold', 'B', () => _format('bold'), Colors.black),
            ('italic', 'I', () => _format('italic'), Colors.black),
            ('underline', 'U', () => _format('underline'), Colors.black),
            (
              'clear-format',
              vi ? 'Xóa định dạng' : 'Clear Formatting',
              () => _format('clear'),
              Colors.black,
            ),
          ]
        : <(String, String, VoidCallback?, Color)>[
            (
              'cut',
              vi ? 'Cắt' : 'Cut',
              selected
                  ? () => state.cutSelection(SelectionChangedCause.toolbar)
                  : null,
              Colors.black,
            ),
            (
              'copy',
              vi ? 'Sao chép' : 'Copy',
              selected
                  ? () => state.copySelection(SelectionChangedCause.toolbar)
                  : null,
              Colors.black,
            ),
            (
              'paste',
              vi ? 'Dán' : 'Paste',
              state.pasteEnabled
                  ? () => state.pasteText(SelectionChangedCause.toolbar)
                  : null,
              Colors.black,
            ),
            (
              'delete',
              vi ? 'Xóa' : 'Delete',
              selected
                  ? () {
                      final value = state.textEditingValue;
                      final selection = value.selection;
                      state.userUpdateTextEditingValue(
                        TextEditingValue(
                          text: value.text.replaceRange(
                            selection.start,
                            selection.end,
                            '',
                          ),
                          selection: TextSelection.collapsed(
                            offset: selection.start,
                          ),
                        ),
                        SelectionChangedCause.toolbar,
                      );
                      state.hideToolbar();
                    }
                  : null,
              const Color(0xFFFF3B30),
            ),
            (
              'format',
              vi ? 'Định dạng' : 'Format',
              selected ? () => setState(() => _formatting = true) : null,
              Colors.black,
            ),
          ];
    return TextSelectionToolbar(
      anchorAbove: anchors.primaryAnchor,
      anchorBelow: anchors.secondaryAnchor ?? anchors.primaryAnchor,
      children: [
        Material(
          key: const ValueKey('word-selection-menu'),
          color: const Color(0xFFF7F7F7),
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: (MediaQuery.sizeOf(context).width - 24).clamp(0, 390),
            height: 40,
            child: Row(
              children: [
                for (var i = 0; i < actions.length; i++) ...[
                  if (i > 0)
                    const VerticalDivider(
                      width: .5,
                      thickness: .5,
                      color: Color(0xFFD1D1D6),
                    ),
                  Expanded(
                    flex:
                        actions[i].$1 == 'copy' ||
                            actions[i].$1 == 'format' ||
                            actions[i].$1 == 'clear-format'
                        ? 2
                        : 1,
                    child: TextButton(
                      key: ValueKey('word-selection-${actions[i].$1}'),
                      onPressed: actions[i].$3,
                      style: TextButton.styleFrom(
                        foregroundColor: actions[i].$4,
                        minimumSize: Size.zero,
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        shape: const RoundedRectangleBorder(),
                      ),
                      child: Text(
                        actions[i].$2,
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: 'SFProText',
                          fontSize: 13,
                          fontWeight: _formatting && i == 0
                              ? FontWeight.bold
                              : FontWeight.normal,
                          fontStyle: _formatting && i == 1
                              ? FontStyle.italic
                              : FontStyle.normal,
                          decoration: _formatting && i == 2
                              ? TextDecoration.underline
                              : TextDecoration.none,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _format(String action) {
    widget.editable.hideToolbar();
    widget.onFormat(action);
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
    for (final node in DocxDocument.paragraphContent(paragraph)) {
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
      final fontFamily = property('rFonts') == null
          ? null
          : _attribute(property('rFonts')!, 'ascii');
      final highlight = _attribute(
        property('highlight') ?? XmlElement(XmlName('unused')),
        'val',
      );
      spans.add(
        TextSpan(
          text: content,
          style: TextStyle(
            fontFamily: fontFamily,
            fontWeight: enabled('b') ? FontWeight.bold : FontWeight.normal,
            fontStyle: enabled('i') ? FontStyle.italic : FontStyle.normal,
            decoration: TextDecoration.combine([
              if (enabled('u')) TextDecoration.underline,
              if (enabled('strike')) TextDecoration.lineThrough,
            ]),
            fontSize: size == null ? null : size / 2,
            color: rgb == null ? null : Color(0xff000000 | rgb),
            backgroundColor: wordHighlightColor(highlight),
          ),
        ),
      );
    }
    return TextSpan(style: style, children: spans);
  }
}

import 'package:document_app/design_system/design_system.dart';
import '../../../src/widgets/presentation_shape_picker.dart';
import 'chart_preview.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';

import 'presentation_document.dart';
import 'shape_preview.dart';
import '../../../src/l10n/app_localizations.dart';

final class PptxEngine implements DocumentEngine<PresentationDocument> {
  const PptxEngine();

  @override
  DocumentFileType get fileType => DocumentFileType.pptx;

  @override
  Future<PresentationDocument> open(Uri source, {String? password}) async {
    if (source.scheme != 'file') {
      throw const UnsupportedFileFailure('non-file PPTX source');
    }
    return compute(
      _decodePresentation,
      await File(source.toFilePath()).readAsBytes(),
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
    this.selectedSlide,
    super.key,
  });

  final PresentationDocument document;
  final void Function(PresentationSnapshot before, PresentationSnapshot after)?
  onEdit;
  final ValueChanged<String>? onSelectionChanged;
  final String? selectedSlide;

  @override
  State<SlideCanvas> createState() => _SlideCanvasState();
}

class _SlideCanvasState extends State<SlideCanvas> {
  late final Map<String, TextEditingController> _controllers;
  String? _selectedPart;

  @override
  void initState() {
    super.initState();
    _controllers = {};
    _selectedPart =
        widget.selectedSlide ?? widget.document.slidePartNames.firstOrNull;
  }

  @override
  void didUpdateWidget(covariant SlideCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedSlide != null) _selectedPart = widget.selectedSlide;
    _syncControllers();
  }

  void _syncControllers() {
    final parts = widget.document.slidePartNames;
    if (!parts.contains(_selectedPart)) _selectedPart = parts.firstOrNull;
    for (final part in _controllers.keys.toList()) {
      if (!parts.contains(part)) _controllers.remove(part)?.dispose();
    }
    for (final part in _controllers.keys.toList()) {
      final text = widget.document.editableText(part);
      final controller = _controllers.putIfAbsent(
        part,
        () => TextEditingController(text: text),
      );
      if (controller.text != text) {
        controller.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
      }
    }
  }

  void _mutate(VoidCallback action) {
    final before = widget.document.snapshot();
    try {
      action();
    } catch (_) {
      widget.document.restore(before);
      AppAnnouncementBar.show(
        context,
        message: AppLocalizations.of(context).unsupportedMessage,
        kind: AppAnnouncementKind.warning,
      );
      return;
    }
    widget.onEdit?.call(before, widget.document.snapshot());
    setState(_syncControllers);
    if (_selectedPart != null) widget.onSelectionChanged?.call(_selectedPart!);
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _showShapes() async {
    final shape = await showPresentationShapePicker(context);
    if (shape == null || !mounted) return;
    final parts = widget.document.slidePartNames;
    if (parts.isEmpty) return;
    final part = parts.contains(_selectedPart) ? _selectedPart! : parts.first;
    _mutate(() => widget.document.insertShape(part, shape));
  }

  void _replaceText(String part, String value) {
    final before = widget.document.snapshot();
    widget.document.replaceSlideText(part, value);
    final after = widget.document.snapshot();
    widget.onEdit?.call(before, after);
  }

  BoxDecoration _slideDecoration(String part) {
    final format = widget.document.slideFormatFor(part);
    final background = switch (format.background) {
      'blue' => Colors.blue.shade50,
      'yellow' => Colors.amber.shade50,
      'green' => Colors.green.shade50,
      _ =>
        format.background.startsWith('#')
            ? Color(
                0xFF000000 |
                    int.parse(format.background.substring(1), radix: 16),
              )
            : Theme.of(context).colorScheme.surface,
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
    final objects = widget.document.visualObjects(part);
    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        children: [
          for (final object in objects)
            Positioned(
              key: ValueKey('$part:${object.id}'),
              left: object.left * constraints.maxWidth,
              top: object.top * constraints.maxHeight,
              width: object.width * constraints.maxWidth,
              height: object.height * constraints.maxHeight,
              child: GestureDetector(
                onTap: !object.editable
                    ? null
                    : () {
                        _selectedPart = part;
                        widget.document.selectedObjectId = object.id;
                        widget.onSelectionChanged?.call(part);
                        setState(_syncControllers);
                      },
                onDoubleTap: object.editable && object.image == null
                    ? () => _editObject(part, object)
                    : null,
                child: object.chart != null
                    ? CustomPaint(
                        painter: PresentationChartPainter(object.chart!),
                      )
                    : object.image != null
                    ? Container(
                        decoration: BoxDecoration(
                          border: object.border == null
                              ? null
                              : Border.all(
                                  color: _hex(object.border!),
                                  width: object.borderWidth,
                                ),
                        ),
                        child: Image.memory(
                          object.image!,
                          fit: BoxFit.fill,
                          errorBuilder: (_, _, _) => const AppIconifyMaterial(
                            Icons.broken_image_rounded,
                          ),
                        ),
                      )
                    : CustomPaint(
                        painter: ShapePreview(
                          object.preset,
                          _hex(object.border ?? '000000'),
                          fillColor: object.fill == null
                              ? Colors.transparent
                              : _hex(object.fill!),
                          strokeWidth: object.borderWidth,
                        ),
                        child: Align(
                          alignment: Alignment.center,
                          child: Text(
                            object.text,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize:
                                  (object.fontSize *
                                          constraints.maxWidth /
                                          widget.document.slideSize.width)
                                      .clamp(6, 72),
                              color: _hex(object.fontColor),
                              fontWeight: object.bold
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              decoration: TextDecoration.combine([
                                if (object.underline) TextDecoration.underline,
                                if (object.strikeThrough)
                                  TextDecoration.lineThrough,
                              ]),
                              fontStyle: object.italic
                                  ? FontStyle.italic
                                  : FontStyle.normal,
                            ),
                          ),
                        ),
                      ),
              ),
            ),
        ],
      ),
    );
  }

  Color _hex(String value) => Color(
    0xFF000000 | (int.tryParse(value.replaceFirst('#', ''), radix: 16) ?? 0),
  );

  Future<void> _editObject(String part, PresentationVisual object) async {
    _selectedPart = part;
    widget.document.selectedObjectId = object.id;
    widget.onSelectionChanged?.call(part);
    final controller = TextEditingController(
      text: widget.document.editableText(part),
    );
    final route = DialogRoute<String>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (context) => AlertDialog(
        title: const Text('Edit text'),
        content: SizedBox(
          width: 480,
          child: TextField(
            controller: controller,
            minLines: 3,
            maxLines: 10,
            autofocus: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    final text = await Navigator.of(context).push(route);
    await route.completed;
    controller.dispose();
    if (mounted && text != null) setState(() => _replaceText(part, text));
  }

  @override
  Widget build(BuildContext context) {
    final parts = widget.document.slidePartNames;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(AppLocalizations.of(context).editorPreviewNotice),
                Text(AppLocalizations.of(context).editorObjectHelp),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      AppLocalizations.of(context).uiSlides,
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    IconButton(
                      tooltip: AppLocalizations.of(context).create,
                      onPressed: parts.isEmpty
                          ? null
                          : () => _mutate(
                              () => _selectedPart = widget.document.addSlide(
                                _selectedPart ?? parts.last,
                              ),
                            ),
                      icon: const AppIconifyMaterial(Icons.add_rounded),
                    ),
                    OutlinedButton.icon(
                      onPressed: _showShapes,
                      icon: const AppIconifyMaterial(Icons.category_rounded),
                      label: Text(AppLocalizations.of(context).uiInsertShape),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          sliver: SliverList.builder(
            itemCount: parts.length,
            itemBuilder: (context, index) {
              final part = parts[index];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    children: [
                      Text('${parts.indexOf(part) + 1} / ${parts.length}'),
                      IconButton(
                        tooltip: AppLocalizations.of(context).editorDuplicate,
                        icon: const AppIconifyMaterial(Icons.copy_rounded),
                        onPressed: () => _mutate(
                          () => _selectedPart = widget.document.duplicateSlide(
                            part,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: AppLocalizations.of(context).editorPrevious,
                        icon: const AppIconifyMaterial(
                          Icons.arrow_upward_rounded,
                        ),
                        onPressed: parts.indexOf(part) == 0
                            ? null
                            : () => _mutate(
                                () => widget.document.moveSlide(
                                  part,
                                  parts.indexOf(part) - 1,
                                ),
                              ),
                      ),
                      IconButton(
                        tooltip: AppLocalizations.of(context).editorNext,
                        icon: const AppIconifyMaterial(
                          Icons.arrow_downward_rounded,
                        ),
                        onPressed: parts.indexOf(part) == parts.length - 1
                            ? null
                            : () => _mutate(
                                () => widget.document.moveSlide(
                                  part,
                                  parts.indexOf(part) + 1,
                                ),
                              ),
                      ),
                      IconButton(
                        tooltip: AppLocalizations.of(context).delete,
                        icon: const AppIconifyMaterial(
                          Icons.delete_outline_rounded,
                        ),
                        onPressed: parts.length < 2
                            ? null
                            : () async {
                                final l = AppLocalizations.of(context);
                                final confirmed = await showDialog<bool>(
                                  context: context,
                                  animationStyle: AppMotion.dialog(context),
                                  builder: (context) => AlertDialog(
                                    title: Text(l.delete),
                                    content: Text(l.deleteConfirmation),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(context, false),
                                        child: Text(l.cancel),
                                      ),
                                      FilledButton(
                                        onPressed: () =>
                                            Navigator.pop(context, true),
                                        child: Text(l.delete),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirmed == true && mounted) {
                                  _mutate(
                                    () => widget.document.deleteSlide(part),
                                  );
                                }
                              },
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final shape in widget.document.shapes(part))
                        ChoiceChip(
                          label: Text(shape.name),
                          avatar: AppIconifyMaterial(switch (shape.preset) {
                            'ellipse' => Icons.circle_rounded,
                            'diamond' => Icons.diamond_rounded,
                            'star5' => Icons.star_outline_rounded,
                            'triangle' => Icons.change_history_rounded,
                            'rightArrow' => Icons.arrow_forward_rounded,
                            _ => Icons.crop_square_rounded,
                          }),
                          selected:
                              widget.document.selectedObjectId == shape.id,
                          onSelected: (_) {
                            _selectedPart = part;
                            widget.document.selectedObjectId = shape.id;
                            widget.onSelectionChanged?.call(part);
                            setState(_syncControllers);
                          },
                        ),
                    ],
                  ),
                  AspectRatio(
                    aspectRatio:
                        widget.document.slideSize.width /
                        widget.document.slideSize.height,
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
              );
            },
          ),
        ),
      ],
    );
  }
}

PresentationDocument _decodePresentation(Uint8List bytes) =>
    PresentationDocument(OoxmlPackage.open(bytes));

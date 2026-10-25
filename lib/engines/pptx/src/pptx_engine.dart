import 'package:document_app/design_system/design_system.dart';
import '../../../src/widgets/presentation_shape_picker.dart';
import 'chart_preview.dart';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';

import 'presentation_document.dart';
import 'shape_preview.dart';
import '../../../src/l10n/app_localizations.dart';
import '../../../src/screens/word_page_indicator.dart';

final class PptxEngine implements DocumentEngine<PresentationDocument> {
  const PptxEngine();

  @override
  DocumentFileType get fileType => DocumentFileType.pptx;

  @override
  Future<PresentationDocument> open(Uri source, {String? password}) async {
    if (source.scheme != 'file') {
      throw const UnsupportedFileFailure('non-file PPTX source');
    }
    final watch = Stopwatch()..start();
    final bytes = await File(source.toFilePath()).readAsBytes();
    if (kDebugMode) {
      debugPrint(
        '[PptxOpen] source-read bytes=${bytes.length} elapsedMs=${watch.elapsedMilliseconds}',
      );
    }
    final document = await compute(_decodePresentation, bytes);
    if (kDebugMode) {
      debugPrint('[PptxOpen] ready elapsedMs=${watch.elapsedMilliseconds}');
    }
    return document;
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
    this.thumbnailSlide,
    bool readOnly = false,
    bool compact = false,
    bool presenting = false,
    super.key,
  }) : _readOnly = readOnly,
       _compact = compact,
       _presenting = presenting;

  final PresentationDocument document;
  final void Function(PresentationSnapshot before, PresentationSnapshot after)?
  onEdit;
  final ValueChanged<String>? onSelectionChanged;
  final String? selectedSlide;
  final String? thumbnailSlide;
  final bool? _readOnly, _compact, _presenting;
  bool get readOnly => _readOnly ?? false;
  bool get compact => _compact ?? false;
  bool get presenting => _presenting ?? false;

  @override
  State<SlideCanvas> createState() => _SlideCanvasState();
}

class _SlideCanvasState extends State<SlideCanvas> {
  late final Map<String, TextEditingController> _controllers;
  String? _selectedPart;
  final _previewScroll = ScrollController();
  final _slideRailScroll = ScrollController();
  bool _pendingPreviewScroll = true;
  bool _slideRailVisible = false;
  double _previewExtent = 0;
  late final PageController _pages;
  int _pageIndex = 0;

  @override
  void initState() {
    super.initState();
    _controllers = {};
    _selectedPart =
        widget.selectedSlide ?? widget.document.slidePartNames.firstOrNull;
    _pageIndex = widget.document.slidePartNames
        .indexOf(_selectedPart ?? '')
        .clamp(0, 100000);
    _pages = PageController(initialPage: _pageIndex);
  }

  @override
  void didUpdateWidget(covariant SlideCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedSlide != oldWidget.selectedSlide ||
        widget.readOnly != oldWidget.readOnly) {
      _pendingPreviewScroll = true;
    }
    if (widget.selectedSlide != null) _selectedPart = widget.selectedSlide;
    if (_slideRailVisible &&
        (widget.selectedSlide != oldWidget.selectedSlide ||
            widget.document.slidePartNames.length !=
                oldWidget.document.slidePartNames.length)) {
      _revealCurrentRailSlide();
    }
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

  void _revealCurrentRailSlide() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_slideRailScroll.hasClients) return;
      final index = widget.document.slidePartNames.indexOf(_selectedPart ?? '');
      if (index < 0) return;
      final position = _slideRailScroll.position;
      final itemExtent = 82.0;
      final target = index * itemExtent;
      _slideRailScroll.jumpTo(target.clamp(0.0, position.maxScrollExtent));
    });
  }

  void _selectPreviewSlide(String part, double extent) {
    final parts = widget.document.slidePartNames;
    final index = parts.indexOf(part);
    if (index < 0) return;
    _selectedPart = part;
    widget.document.selectedObjectId = null;
    widget.onSelectionChanged?.call(part);
    if (_previewScroll.hasClients) {
      _previewScroll.animateTo(
        index * extent,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
      );
    }
    setState(_syncControllers);
  }

  void _updateCurrentSlide(List<String> parts, double extent, double offset) {
    if (parts.isEmpty || extent <= 0) return;
    final index = (offset / extent).floor().clamp(0, parts.length - 1);
    final part = parts[index];
    if (_selectedPart == part) return;
    _selectedPart = part;
    widget.document.selectedObjectId = null;
    widget.onSelectionChanged?.call(part);
    setState(() {});
  }

  void _mutate(VoidCallback action) {
    if (widget.readOnly) return;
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
    _previewScroll.dispose();
    _slideRailScroll.dispose();
    _pages.dispose();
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
      borderRadius: BorderRadius.circular(
        widget.compact || widget.presenting ? 0 : 12,
      ),
    );
  }

  Widget _slideContent(String part) {
    final objects = widget.document.visualObjects(part);
    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        children: [
          for (final (index, object) in objects.indexed)
            Positioned(
              key: ValueKey('$part:$index:${object.id}'),
              left: object.left * constraints.maxWidth,
              top: object.top * constraints.maxHeight,
              width: object.width * constraints.maxWidth,
              height: object.height * constraints.maxHeight,
              child: Transform.rotate(
                angle: object.rotationDegrees * math.pi / 180,
                child: Transform.scale(
                  scaleX: object.flipHorizontal ? -1 : 1,
                  scaleY: object.flipVertical ? -1 : 1,
                  child: GestureDetector(
                    onTap: widget.readOnly || !object.editable
                        ? null
                        : () {
                            _selectedPart = part;
                            widget.document.selectedObjectId = object.id;
                            widget.onSelectionChanged?.call(part);
                            setState(_syncControllers);
                          },
                    onDoubleTap:
                        !widget.readOnly &&
                            object.editable &&
                            object.image == null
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
                            child: ClipPath(
                              clipper: PresentationPictureClipper(
                                customPathData: object.customPathData,
                                preset: object.preset,
                              ),
                              child: _PptxPicture(
                                bytes: object.image!,
                                isSvg: object.imageIsSvg,
                                cropLeft: object.cropLeft,
                                cropTop: object.cropTop,
                                cropRight: object.cropRight,
                                cropBottom: object.cropBottom,
                              ),
                            ),
                          )
                        : CustomPaint(
                            isComplex: object.customPathData != null,
                            painter: ShapePreview(
                              object.preset,
                              _hex(object.border ?? '000000'),
                              fillColor: object.fill == null
                                  ? Colors.transparent
                                  : _hex(object.fill!),
                              strokeWidth: object.borderWidth,
                              customPathData: object.customPathData,
                            ),
                            child: Align(
                              alignment: switch (object.textAlign) {
                                'ctr' => Alignment.center,
                                'r' => Alignment.centerRight,
                                _ => Alignment.centerLeft,
                              },
                              child: Text(
                                object.text,
                                textAlign: switch (object.textAlign) {
                                  'ctr' => TextAlign.center,
                                  'r' => TextAlign.right,
                                  'just' => TextAlign.justify,
                                  _ => TextAlign.left,
                                },
                                style: TextStyle(
                                  fontFamily: object.fontFamily,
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
                                    if (object.underline)
                                      TextDecoration.underline,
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
      builder: (context) => AppDialog(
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

  Widget _slidePage(String part) => AspectRatio(
    aspectRatio:
        widget.document.slideSize.width / widget.document.slideSize.height,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(
        widget.compact || widget.presenting ? 0 : 12,
      ),
      child: DecoratedBox(
        decoration: _slideDecoration(part),
        child: _slideContent(part),
      ),
    ),
  );

  void _turnPage(int delta) {
    final target = (_pageIndex + delta).clamp(
      0,
      widget.document.slidePartNames.length - 1,
    );
    _pages.animateToPage(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  Widget _presentation(List<String> parts) => Focus(
    autofocus: true,
    onKeyEvent: (_, event) {
      if (event is! KeyDownEvent) return KeyEventResult.ignored;
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        Navigator.of(context).maybePop();
      } else if ([
        LogicalKeyboardKey.arrowRight,
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.space,
      ].contains(event.logicalKey)) {
        _turnPage(1);
      } else if ([
        LogicalKeyboardKey.arrowLeft,
        LogicalKeyboardKey.arrowUp,
      ].contains(event.logicalKey)) {
        _turnPage(-1);
      } else {
        return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    },
    child: ColoredBox(
      color: Colors.black,
      child: Stack(
        children: [
          PageView.builder(
            controller: _pages,
            itemCount: parts.length,
            onPageChanged: (index) {
              setState(() => _pageIndex = index);
              widget.onSelectionChanged?.call(parts[index]);
            },
            itemBuilder: (_, index) => LayoutBuilder(
              builder: (context, bounds) {
                final ratio =
                    widget.document.slideSize.width /
                    widget.document.slideSize.height;
                final width = bounds.maxWidth.clamp(
                  0.0,
                  bounds.maxHeight * ratio,
                );
                return Center(
                  child: SizedBox(
                    width: width,
                    child: _slidePage(parts[index]),
                  ),
                );
              },
            ),
          ),
          Positioned(
            top: 0,
            right: 4,
            child: SafeArea(
              child: IconButton(
                key: const ValueKey('presentation-close'),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                color: Colors.white,
                style: IconButton.styleFrom(backgroundColor: Colors.black54),
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.close),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Center(
                child: Material(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(24),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: const ValueKey('presentation-previous'),
                        tooltip: AppLocalizations.of(context).editorPrevious,
                        color: Colors.white,
                        disabledColor: Colors.white30,
                        onPressed: _pageIndex > 0 ? () => _turnPage(-1) : null,
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Text(
                        '${_pageIndex + 1} / ${parts.length}',
                        style: const TextStyle(color: Colors.white),
                      ),
                      IconButton(
                        key: const ValueKey('presentation-next'),
                        tooltip: AppLocalizations.of(context).editorNext,
                        color: Colors.white,
                        disabledColor: Colors.white30,
                        onPressed: _pageIndex < parts.length - 1
                            ? () => _turnPage(1)
                            : null,
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final parts = widget.document.slidePartNames;
    if (widget.thumbnailSlide case final part? when parts.contains(part)) {
      return _slidePage(part);
    }
    if (widget.presenting && parts.isNotEmpty) return _presentation(parts);
    if (widget.readOnly || widget.compact) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final ratio =
              widget.document.slideSize.width /
              widget.document.slideSize.height;
          final extent =
              (constraints.maxWidth - (widget.compact ? 0 : 24)).clamp(
                    1.0,
                    double.infinity,
                  ) /
                  ratio +
              (widget.compact ? 8 : 44);
          if (_pendingPreviewScroll || _previewExtent != extent) {
            _pendingPreviewScroll = false;
            _previewExtent = extent;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted || !_previewScroll.hasClients) return;
              final index = parts
                  .indexOf(_selectedPart ?? '')
                  .clamp(0, parts.length);
              _previewScroll.jumpTo(
                (index * extent).clamp(
                  0.0,
                  _previewScroll.position.maxScrollExtent,
                ),
              );
            });
          }
          return Stack(
            children: [
              NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (notification is ScrollUpdateNotification) {
                    _updateCurrentSlide(
                      parts,
                      extent,
                      notification.metrics.pixels,
                    );
                  }
                  return false;
                },
                child: ListView.builder(
                  controller: _previewScroll,
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.compact ? 0 : 12,
                  ),
                  itemExtent: extent,
                  itemCount: parts.length,
                  itemBuilder: (context, index) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!widget.compact)
                        SizedBox(
                          height: 28,
                          child: Center(
                            child: Text('${index + 1} / ${parts.length}'),
                          ),
                        ),
                      AspectRatio(
                        aspectRatio: ratio,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(
                            widget.compact || widget.presenting ? 0 : 12,
                          ),
                          child: DecoratedBox(
                            decoration: _slideDecoration(parts[index]),
                            child: GestureDetector(
                              onTap: () =>
                                  _selectPreviewSlide(parts[index], extent),
                              child: _slideContent(parts[index]),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (widget.compact && parts.isNotEmpty)
                Positioned(
                  top: 14,
                  left: 14,
                  child: WordPageIndicator(
                    key: const ValueKey('pptx-page-indicator'),
                    current:
                        parts
                            .indexOf(_selectedPart ?? '')
                            .clamp(0, parts.length - 1) +
                        1,
                    total: parts.length,
                    onTap: () {
                      setState(() => _slideRailVisible = !_slideRailVisible);
                      if (_slideRailVisible) _revealCurrentRailSlide();
                    },
                  ),
                ),
              if (widget.compact && _slideRailVisible && parts.isNotEmpty)
                Positioned(
                  top: 0,
                  right: 0,
                  bottom: 0,
                  width: 124,
                  child: _PresentationSlideRail(
                    controller: _slideRailScroll,
                    document: widget.document,
                    parts: parts,
                    selectedPart: _selectedPart,
                    slideRatio: ratio,
                    onSelect: (part) => _selectPreviewSlide(part, extent),
                    onClose: () => setState(() => _slideRailVisible = false),
                  ),
                ),
            ],
          );
        },
      );
    }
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
                                  builder: (context) => AppDialog(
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
                        child: _slideContent(part),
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

class _PresentationSlideRail extends StatelessWidget {
  const _PresentationSlideRail({
    required this.controller,
    required this.document,
    required this.parts,
    required this.selectedPart,
    required this.slideRatio,
    required this.onSelect,
    required this.onClose,
  });

  final ScrollController controller;
  final PresentationDocument document;
  final List<String> parts;
  final String? selectedPart;
  final double slideRatio;
  final ValueChanged<String> onSelect;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    elevation: 8,
    child: Column(
      children: [
        SizedBox(
          height: 42,
          child: Row(
            children: [
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  AppLocalizations.of(context).uiSlides,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              IconButton(
                key: const ValueKey('pptx-slide-rail-close'),
                onPressed: onClose,
                icon: const Icon(Icons.close, size: 18),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            controller: controller,
            itemCount: parts.length,
            itemExtent: 82,
            padding: const EdgeInsets.symmetric(vertical: 4),
            itemBuilder: (context, index) {
              final part = parts[index];
              final selected = part == selectedPart;
              final active = Theme.of(context).colorScheme.primary;
              return InkWell(
                key: ValueKey('pptx-slide-preview-${index + 1}'),
                onTap: () => onSelect(part),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 3, 8, 5),
                  child: Column(
                    children: [
                      Expanded(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: selected
                                  ? active
                                  : const Color(0xFFD1D1D1),
                              width: selected ? 2 : 1,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(1),
                            child: ClipRect(
                              child: AspectRatio(
                                aspectRatio: slideRatio,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.surface,
                                  ),
                                  child: IgnorePointer(
                                    child: SlideCanvas(
                                      document: document,
                                      selectedSlide: part,
                                      thumbnailSlide: part,
                                      readOnly: true,
                                      compact: true,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 12,
                        child: Text(
                          '${index + 1}',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _PptxPicture extends StatelessWidget {
  const _PptxPicture({
    required this.bytes,
    this.isSvg = false,
    required this.cropLeft,
    required this.cropTop,
    required this.cropRight,
    required this.cropBottom,
  });

  final Uint8List bytes;
  final bool isSvg;
  final double cropLeft, cropTop, cropRight, cropBottom;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final height = constraints.maxHeight;
      final pixelRatio = MediaQuery.devicePixelRatioOf(context);
      final visibleWidth = (1 - cropLeft - cropRight).clamp(.02, 1.0);
      final visibleHeight = (1 - cropTop - cropBottom).clamp(.02, 1.0);
      final imageWidth = width / visibleWidth;
      final imageHeight = height / visibleHeight;
      final horizontalCrop = cropLeft + cropRight;
      final verticalCrop = cropTop + cropBottom;
      final alignmentX = horizontalCrop == 0
          ? 0.0
          : (2 * cropLeft / horizontalCrop) - 1;
      final alignmentY = verticalCrop == 0
          ? 0.0
          : (2 * cropTop / verticalCrop) - 1;
      return ClipRect(
        child: OverflowBox(
          alignment: Alignment(alignmentX, alignmentY),
          minWidth: imageWidth,
          maxWidth: imageWidth,
          minHeight: imageHeight,
          maxHeight: imageHeight,
          child: isSvg
              ? SvgPicture.memory(
                  bytes,
                  width: imageWidth,
                  height: imageHeight,
                  fit: BoxFit.fill,
                  placeholderBuilder: (_) => const Center(
                    child: SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              : Image.memory(
                  bytes,
                  width: imageWidth,
                  height: imageHeight,
                  cacheWidth: (imageWidth * pixelRatio)
                      .round()
                      .clamp(1, 2048)
                      .toInt(),
                  cacheHeight: (imageHeight * pixelRatio)
                      .round()
                      .clamp(1, 2048)
                      .toInt(),
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium,
                  gaplessPlayback: true,
                  frameBuilder: (context, child, frame, synchronousLoad) =>
                      frame != null || synchronousLoad
                      ? child
                      : const Center(
                          child: SizedBox.square(
                            dimension: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                  errorBuilder: (_, _, _) =>
                      const AppIconifyMaterial(Icons.broken_image_rounded),
                ),
        ),
      );
    },
  );
}

PresentationDocument _decodePresentation(Uint8List bytes) {
  final watch = Stopwatch()..start();
  final document = PresentationDocument(OoxmlPackage.open(bytes));
  if (kDebugMode) {
    debugPrint(
      '[PptxOpen] package-decoded elapsedMs=${watch.elapsedMilliseconds}',
    );
  }
  document.prepareInitialPreview();
  if (kDebugMode) {
    debugPrint(
      '[PptxOpen] first-slide-prepared elapsedMs=${watch.elapsedMilliseconds}',
    );
  }
  return document;
}

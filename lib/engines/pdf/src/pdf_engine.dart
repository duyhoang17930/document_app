import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart' hide PdfRect;
import 'package:pdf_document/pdf_document.dart' show PdfRect;

import 'package:document_app/core/document_app_core.dart';

import 'pdf_mutation.dart';
import 'pdf_binary_save_service.dart';
import 'pdf_placement_overlay.dart';
import 'pdf_text_redaction.dart';
export 'pdf_placement_overlay.dart' show PdfCanvasTool;

class PdfSource {
  PdfSource(this.path, Uint8List bytes, {String? password})
    : _password = password ?? '',
      adapter = PdfEditingMutationAdapter(bytes, password: password ?? ''),
      viewer = PdfViewerController();

  final String path;
  final String _password;
  final PdfEditingMutationAdapter adapter;
  final PdfViewerController viewer;
  PdfTextSearcher? _searcher;
  bool _disposed = false;
  final searchState = ValueNotifier<int>(0);
  bool hasSearch = false;
  bool get hasSearchMatches => _searcher?.hasMatches ?? false;
  int get searchMatchCount => _searcher?.matches.length ?? 0;
  ({int pageIndex, PdfRect rect})? markedTextAnnotation;
  bool get hasSelectedText =>
      markedTextAnnotation != null ||
      (viewer.isReady && viewer.textSelectionDelegate.hasSelectedText);

  Future<Map<int, List<PdfRect>>> selectedTextRedactionRegions() async {
    // Native selection changes are debounced by pdfrx. Read its current state
    // before the last annotation selection so Apply cannot use a stale box.
    if (viewer.isReady && viewer.textSelectionDelegate.hasSelectedText) {
      final ranges = await viewer.textSelectionDelegate.getSelectedTextRanges();
      return pdfTextRedactionRegions(ranges, adapter.pageTextBounds);
    }
    final annotation = markedTextAnnotation;
    if (annotation != null) {
      return {
        annotation.pageIndex: [annotation.rect],
      };
    }
    return {};
  }

  void _notifySearchState() {
    if (!_disposed) searchState.value++;
  }

  Uint8List get bytes => adapter.bytes;

  bool get isModified => adapter.isModified;

  String get password => _password;

  int _revision = 0;

  int get revision => _revision;

  void markViewerDirty() {
    markedTextAnnotation = null;
    _revision++;
    _searcher?.dispose();
    _searcher = null;
  }

  void attachSearcher() {
    if (_disposed || _searcher != null) return;
    if (viewer.isReady) {
      _searcher = PdfTextSearcher(viewer)..addListener(_notifySearchState);
      _notifySearchState();
      return;
    }
    // pdfrx 2.2.24's notifyFirstChange removes its listener from inside
    // PdfViewerController._notifyListeners, which can throw a
    // ConcurrentModificationError during the first layout animation.
    // Poll readiness instead so no listener is modified during notification.
    Future<void>.delayed(const Duration(milliseconds: 50), attachSearcher);
  }

  void search(String query) {
    hasSearch = true;
    _searcher?.startTextSearch(query, searchImmediately: true);
  }

  Future<void> nextMatch() async {
    await _searcher?.goToNextMatch();
  }

  Future<void> previousMatch() async {
    await _searcher?.goToPrevMatch();
  }

  void dispose() {
    _disposed = true;
    _searcher?.dispose();
    searchState.dispose();
  }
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
    final path = source.toFilePath();
    return PdfSource(path, await File(path).readAsBytes(), password: password);
  }

  @override
  Widget buildViewer(PdfSource model) => PdfEditorViewer(source: model);

  @override
  void perform(EditCommand command, PdfSource model) => command.apply();

  @override
  Future<void> save(PdfSource model, Uri target) async {
    if (target.scheme != 'file') {
      throw const UnsupportedFileFailure('non-file PDF target');
    }
    final savedBytes = model.bytes;
    await const PdfBinarySaveService().save(
      savedBytes,
      File(target.toFilePath()),
      password: model.password,
    );
    model.adapter.markSaved(savedBytes);
  }

  @override
  Future<Uri> export(PdfSource model, String format) {
    throw const UnsupportedFileFailure('PDF export format is not enabled');
  }
}

class PdfEditorViewer extends StatefulWidget {
  const PdfEditorViewer({
    required this.source,
    this.readOnly = false,
    this.onSelectionChanged,
    this.tool = PdfCanvasTool.select,
    this.onNoteRequested,
    this.onAreaSelected,
    super.key,
  });

  final PdfSource source;
  final bool readOnly;
  final VoidCallback? onSelectionChanged;
  final PdfCanvasTool tool;
  final void Function(int pageIndex, Offset point)? onNoteRequested;
  final void Function(int pageIndex, PdfRect rect)? onAreaSelected;

  @override
  State<PdfEditorViewer> createState() => _PdfEditorViewerState();
}

class _PdfEditorViewerState extends State<PdfEditorViewer> {
  Matrix4? _gestureViewport;
  bool _statusScheduled = false;
  void _rememberViewport() {
    if (widget.source.viewer.isReady) {
      _gestureViewport = widget.source.viewer.value.clone();
    }
  }

  void _searchChanged() {
    if (_statusScheduled) return;
    _statusScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _statusScheduled = false;
      if (!mounted) return;
      setState(() {});
      widget.onSelectionChanged?.call();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    widget.source.searchState.removeListener(_searchChanged);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant PdfEditorViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      oldWidget.source.searchState.removeListener(_searchChanged);
      widget.source.searchState.addListener(_searchChanged);
    }
    if (oldWidget.tool == PdfCanvasTool.markText &&
        widget.tool != oldWidget.tool) {
      widget.source.markedTextAnnotation = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.source.viewer.isReady) {
          widget.source.viewer.textSelectionDelegate.clearTextSelection();
        }
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.source.attachSearcher();
    });
  }

  @override
  void initState() {
    super.initState();
    widget.source.searchState.addListener(_searchChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.source.attachSearcher();
    });
  }

  @override
  Widget build(BuildContext context) {
    return PdfViewer.data(
      widget.source.bytes,
      key: ValueKey('${widget.source.path}:${widget.source.revision}'),
      sourceName: '${widget.source.path}:${widget.source.revision}',
      controller: widget.source.viewer,
      initialPageNumber: widget.source.adapter.activePageIndex + 1,
      passwordProvider: () => widget.source.password,
      params: PdfViewerParams(
        textSelectionParams: widget.tool == PdfCanvasTool.markText
            ? PdfTextSelectionParams(
                enableSelectionHandles: false,
                onTextSelectionChange: (_) {
                  if (widget
                      .source
                      .viewer
                      .textSelectionDelegate
                      .hasSelectedText) {
                    widget.source.markedTextAnnotation = null;
                  }
                  _searchChanged();
                },
                showContextMenuAutomatically: false,
              )
            : null,
        onGeneralTap: widget.tool != PdfCanvasTool.markText
            ? null
            : (_, controller, details) {
                if (details.type != PdfViewerGeneralTapType.tap) return false;
                widget.source.markedTextAnnotation = null;
                controller.textSelectionDelegate.selectWord(
                  details.documentPosition,
                );
                return true;
              },
        onViewerReady: (_, controller) {
          final viewport = _gestureViewport;
          _gestureViewport = null;
          if (viewport != null) {
            controller.goTo(viewport, duration: Duration.zero);
          }
        },
        pageOverlaysBuilder: (context, pageRect, page) => [
          if (!widget.readOnly && widget.tool == PdfCanvasTool.markText)
            for (final rect in widget.source.adapter.freeTextRects(
              page.pageNumber - 1,
            ))
              Positioned.fromRect(
                rect: pdfDisplayRect(
                  rect,
                  pageRect.size,
                  widget.source.adapter.pageCropBox(page.pageNumber - 1),
                  widget.source.adapter.pageRotation(page.pageNumber - 1),
                ),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _markTextAnnotation(page.pageNumber - 1, rect),
                  onPanStart: (_) =>
                      _markTextAnnotation(page.pageNumber - 1, rect),
                  child: ColoredBox(
                    color:
                        widget.source.markedTextAnnotation?.pageIndex ==
                                page.pageNumber - 1 &&
                            widget.source.markedTextAnnotation?.rect == rect
                        ? Colors.blue.withValues(alpha: .25)
                        : Colors.transparent,
                  ),
                ),
              ),
          if (!widget.readOnly && widget.tool != PdfCanvasTool.markText)
            Positioned.fill(
              child: PdfAnnotationOverlay(
                adapter: widget.source.adapter,
                pageIndex: page.pageNumber - 1,
                tool: widget.tool,
                onNoteRequested: (pageIndex, point) {
                  _rememberViewport();
                  widget.onNoteRequested?.call(pageIndex, point);
                },
                onAreaSelected: (pageIndex, rect) {
                  _rememberViewport();
                  widget.onAreaSelected?.call(pageIndex, rect);
                },
                onSelected: _searchChanged,
                onChanged: () {
                  _rememberViewport();
                  widget.source.markViewerDirty();
                  _searchChanged();
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) widget.source.attachSearcher();
                  });
                },
              ),
            ),
        ],
        onPageChanged: (page) {
          if (page != null && mounted) {
            widget.source.adapter.activatePage(page - 1);
            _searchChanged();
          }
        },
      ),
    );
  }

  void _markTextAnnotation(int pageIndex, PdfRect rect) {
    widget.source.viewer.textSelectionDelegate.clearTextSelection();
    widget.source.markedTextAnnotation = (pageIndex: pageIndex, rect: rect);
    _searchChanged();
  }
}

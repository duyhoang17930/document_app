import 'package:document_app/design_system/design_system.dart';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import 'package:document_app/core/document_app_core.dart';

import 'pdf_mutation.dart';
import 'pdf_binary_save_service.dart';
import 'pdf_placement_overlay.dart';
import '../../../src/l10n/app_localizations.dart';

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
  void _notifySearchState() {
    if (!_disposed) searchState.value++;
  }

  Uint8List get bytes => adapter.bytes;

  bool get isModified => adapter.isModified;

  String get password => _password;

  int _revision = 0;

  int get revision => _revision;

  void markViewerDirty() {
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
    super.key,
  });

  final PdfSource source;
  final bool readOnly;
  final VoidCallback? onSelectionChanged;

  @override
  State<PdfEditorViewer> createState() => _PdfEditorViewerState();
}

class _PdfEditorViewerState extends State<PdfEditorViewer> {
  int _pageNumber = 1;
  bool _placing = false;
  PdfPointerMode _pointerMode = PdfPointerMode.select;
  bool _statusScheduled = false;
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.source.attachSearcher();
    });
  }

  @override
  void initState() {
    super.initState();
    _pageNumber = widget.source.adapter.activePageIndex + 1;
    widget.source.searchState.addListener(_searchChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.source.attachSearcher();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        PdfViewer.data(
          widget.source.bytes,
          key: ValueKey('${widget.source.path}:${widget.source.revision}'),
          sourceName: '${widget.source.path}:${widget.source.revision}',
          controller: widget.source.viewer,
          initialPageNumber: widget.source.adapter.activePageIndex + 1,
          passwordProvider: () => widget.source.password,
          params: PdfViewerParams(
            pageOverlaysBuilder: (context, pageRect, page) => [
              if (_placing && !widget.readOnly)
                Positioned.fill(
                  child: PdfPlacementOverlay(
                    adapter: widget.source.adapter,
                    pageIndex: page.pageNumber - 1,
                    mode: _pointerMode,
                    onChanged: () {
                      widget.source.markViewerDirty();
                      setState(() {});
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) widget.source.attachSearcher();
                      });
                      widget.onSelectionChanged?.call();
                    },
                    onSelected: () {
                      if (_pointerMode == PdfPointerMode.select) {
                        setState(() => _placing = false);
                      }
                      widget.onSelectionChanged?.call();
                    },
                  ),
                ),
            ],
            onPageChanged: (page) {
              if (page != null && mounted) {
                widget.source.adapter.activatePage(page - 1);
                setState(() => _pageNumber = page);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) widget.onSelectionChanged?.call();
                });
              }
            },
          ),
        ),
        if (!widget.readOnly)
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: Material(
              color: Theme.of(
                context,
              ).colorScheme.surface.withValues(alpha: .95),
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () => setState(() {
                        _placing = !_placing;
                        _pointerMode = PdfPointerMode.select;
                      }),
                      icon: AppIconifyMaterial(
                        _placing
                            ? Icons.close_rounded
                            : Icons.crop_free_rounded,
                      ),
                      label: Text(
                        _placing
                            ? AppLocalizations.of(context).done
                            : AppLocalizations.of(context).select,
                      ),
                    ),
                    IconButton(
                      tooltip: AppLocalizations.of(context).pdfMoveItem,
                      isSelected:
                          _placing && _pointerMode == PdfPointerMode.move,
                      icon: const AppIconifyMaterial(Icons.open_with_rounded),
                      onPressed: () => setState(() {
                        _placing =
                            !(_placing && _pointerMode == PdfPointerMode.move);
                        _pointerMode = PdfPointerMode.move;
                      }),
                    ),
                    IconButton(
                      tooltip: AppLocalizations.of(context).pdfEraseItem,
                      isSelected:
                          _placing && _pointerMode == PdfPointerMode.erase,
                      icon: const AppIconifyMaterial(
                        Icons.delete_outline_rounded,
                      ),
                      onPressed: () => setState(() {
                        _placing =
                            !(_placing && _pointerMode == PdfPointerMode.erase);
                        _pointerMode = PdfPointerMode.erase;
                      }),
                    ),
                    // The controller's value is unavailable until pdfrx attaches
                    // its viewer state, including while reloading the document.
                    ListenableBuilder(
                      listenable: widget.source.viewer,
                      builder: (context, child) => Text(
                        AppLocalizations.of(context).pdfPageStatus(
                          _pageNumber.clamp(1, widget.source.adapter.pageCount),
                          widget.source.adapter.pageCount,
                          widget.source.viewer.isReady
                              ? (widget.source.viewer.currentZoom * 100).round()
                              : 100,
                        ),
                      ),
                    ),
                    if (widget.source.adapter.placement != null)
                      Text(AppLocalizations.of(context).pdfAreaSelected),
                    if (widget.source.hasSearch)
                      Text(
                        AppLocalizations.of(
                          context,
                        ).pdfSearchStatus(widget.source.searchMatchCount),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

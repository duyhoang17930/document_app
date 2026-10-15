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
      _searcher = PdfTextSearcher(viewer);
      return;
    }
    // pdfrx 2.2.24's notifyFirstChange removes its listener from inside
    // PdfViewerController._notifyListeners, which can throw a
    // ConcurrentModificationError during the first layout animation.
    // Poll readiness instead so no listener is modified during notification.
    Future<void>.delayed(const Duration(milliseconds: 50), attachSearcher);
  }

  void search(String query) {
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
    this.onSelectionChanged,
    super.key,
  });

  final PdfSource source;
  final VoidCallback? onSelectionChanged;

  @override
  State<PdfEditorViewer> createState() => _PdfEditorViewerState();
}

class _PdfEditorViewerState extends State<PdfEditorViewer> {
  int _pageNumber = 1;
  bool _placing = false;

  @override
  void didUpdateWidget(covariant PdfEditorViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.source.attachSearcher();
    });
  }

  @override
  void initState() {
    super.initState();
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
              if (_placing)
                Positioned.fill(
                  child: PdfPlacementOverlay(
                    adapter: widget.source.adapter,
                    pageIndex: page.pageNumber - 1,
                    onSelected: () {
                      setState(() => _placing = false);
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
        Positioned(
          left: 8,
          bottom: 8,
          child: FilledButton.tonalIcon(
            onPressed: () => setState(() => _placing = !_placing),
            icon: Icon(_placing ? Icons.close : Icons.crop_free),
            label: Text(
              _placing
                  ? AppLocalizations.of(context).done
                  : AppLocalizations.of(context).select,
            ),
          ),
        ),
        Positioned(
          right: 12,
          bottom: 12,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(
                context,
              ).colorScheme.surface.withValues(alpha: .92),
              borderRadius: BorderRadius.circular(18),
              boxShadow: const [
                BoxShadow(color: Color(0x22000000), blurRadius: 8),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text('Page $_pageNumber'),
            ),
          ),
        ),
      ],
    );
  }
}

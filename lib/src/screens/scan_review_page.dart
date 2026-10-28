import '../l10n/app_localizations.dart';
import 'dart:io';
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/scan/engine_scan.dart';

import 'scan_ocr_page.dart';
import 'scan_crop_page.dart';
import '../services/tool_output_store.dart';

class ScanReviewPage extends StatefulWidget {
  const ScanReviewPage({required this.pages, super.key});

  final List<ScanPage> pages;

  @override
  State<ScanReviewPage> createState() => _ScanReviewPageState();
}

class _ScanReviewPageState extends State<ScanReviewPage> {
  late final List<ScanPage> _pages = [...widget.pages];
  final Set<String> _grayscale = <String>{};
  final Map<String, Rect> _crops = {};
  final Map<String, Future<Uint8List>> _previews = {};
  final Map<String, int> _rotations = <String, int>{};
  bool _exporting = false;

  @override
  void dispose() {
    unawaited(CunningScannerService.disposePages(widget.pages));
    super.dispose();
  }

  Future<void> _export() async {
    if (_pages.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    try {
      final bytes = await const DefaultImageToPdfService().convertStream(
        _transformedImageStream(),
        totalImages: _pages.length,
      );
      if (mounted) {
        context.pushReplacement(
          '/tool-preview',
          extra: ToolOutputDraft(
            primary: ToolOutputPart(
              bytes: bytes,
              type: DocumentFileType.pdf,
              name: 'Scan-${DateTime.now().millisecondsSinceEpoch}.pdf',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        AppAnnouncementBar.show(
          context,
          message: AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<List<Uint8List>> _transformedImages() async {
    final images = <Uint8List>[];
    var totalBytes = 0;
    for (final page in _pages) {
      final bytes = await _transformedImage(page);
      totalBytes += bytes.length;
      if (totalBytes > 192 * 1024 * 1024) {
        throw const FormatException('Scanned pages are too large for OCR.');
      }
      images.add(bytes);
    }
    return images;
  }

  Stream<Uint8List> _transformedImageStream() async* {
    for (final page in _pages) {
      yield await _transformedImage(page);
    }
  }

  Future<Uint8List> _transformedImage(
    ScanPage page, {
    int? maxDimension,
  }) async {
    final bytes = await File(page.path).readAsBytes();
    final rotation = _rotations[page.path] ?? 0;
    final grayscale = _grayscale.contains(page.path);
    final crop = _crops[page.path];
    if (rotation == 0 && !grayscale && crop == null && maxDimension == null) {
      return bytes;
    }
    return const ScanImageTransformer().transformInBackground(
      bytes,
      rotationQuarterTurns: rotation,
      grayscale: grayscale,
      cropBounds: crop,
      maxDimension: maxDimension,
    );
  }

  Future<void> _runOcr() async {
    if (_pages.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    try {
      final images = await _transformedImages();
      if (!mounted) return;
      context.push(
        '/ocr-review',
        extra: OcrReviewArgs(
          pages: [
            for (var index = 0; index < images.length; index++)
              OcrImagePage(
                bytes: images[index],
                name: 'scan-page-${index + 1}.png',
                pageIndex: index,
              ),
          ],
          baseName: 'Scan-${DateTime.now().millisecondsSinceEpoch}',
        ),
      );
    } catch (_) {
      if (mounted) {
        AppAnnouncementBar.show(
          context,
          message: AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _showPageActions(int index) {
    showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const AppIconifyMaterial(Icons.crop_outlined),
              title: Text(AppLocalizations.of(context).uiCrop),
              onTap: () {
                Navigator.pop(context);
                _crop(_pages[index]);
              },
            ),
            ListTile(
              leading: const AppIconifyMaterial(Icons.tune_outlined),
              title: Text(AppLocalizations.of(context).uiColorFilter),
              onTap: () {
                Navigator.pop(context);
                setState(() => _toggle(_grayscale, _pages[index].path));
              },
            ),
            ListTile(
              leading: const AppIconifyMaterial(Icons.rotate_right_outlined),
              title: Text(AppLocalizations.of(context).uiRotate),
              onTap: () {
                Navigator.pop(context);
                final path = _pages[index].path;
                setState(() {
                  _rotations[path] = ((_rotations[path] ?? 0) + 1) % 4;
                  _crops.remove(path);
                });
              },
            ),
            ListTile(
              leading: const AppIconifyMaterial(
                Icons.delete_outline,
                color: Colors.red,
              ),
              title: Text(
                AppLocalizations.of(context).editorDelete,
                style: TextStyle(color: Colors.red),
              ),
              onTap: () {
                Navigator.pop(context);
                setState(() => _pages.removeAt(index));
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isVi = Localizations.localeOf(context).languageCode == 'vi';
    final pageCountText = isVi
        ? '${_pages.length} trang'
        : '${_pages.length} ${_pages.length == 1 ? 'page' : 'pages'}';

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        leadingWidth: 84,
        leading: TextButton(
          onPressed: () => context.pop(),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          ),
          child: Text(
            AppLocalizations.of(context).cancel,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.visible,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        title: Text(
          pageCountText,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.xs),
            child: TextButton(
              onPressed: _exporting || _pages.isEmpty ? null : _export,
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.primary,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              ),
              child: Text(
                AppLocalizations.of(context).done,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
      body: _pages.isEmpty
          ? const Center(child: Text('No scan pages.'))
          : ReorderableListView.builder(
              padding: const EdgeInsets.all(AppSpacing.lg),
              itemCount: _pages.length,
              // ignore: deprecated_member_use
              onReorder: (oldIndex, newIndex) => setState(() {
                if (oldIndex < newIndex) newIndex -= 1;
                final page = _pages.removeAt(oldIndex);
                _pages.insert(newIndex, page);
              }),
              itemBuilder: (context, index) {
                final page = _pages[index];
                return Card(
                  key: ValueKey(page.path),
                  child: ListTile(
                    leading: _preview(page),
                    title: Text('Page ${index + 1}'),
                    subtitle: Text(
                      AppLocalizations.of(context).uiDragToReorder,
                    ),
                    trailing: IconButton(
                      icon: const AppIconifyMaterial(Icons.more_horiz),
                      onPressed: () => _showPageActions(index),
                    ),
                  ),
                );
              },
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _exporting || _pages.isEmpty ? null : _runOcr,
                  icon: const AppIconifyMaterial(Icons.text_snippet_outlined),
                  label: Text(AppLocalizations.of(context).uiRunOCR),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _exporting || _pages.isEmpty ? null : _export,
                  icon: _exporting
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const AppIconifyMaterial(Icons.picture_as_pdf_outlined),
                  label: Text(AppLocalizations.of(context).uiExportPDF),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _toggle(Set<String> values, String value) {
    if (!values.add(value)) values.remove(value);
  }

  Future<void> _crop(ScanPage page) async {
    try {
      final bytes = await _transformedImage(page, maxDimension: 1600);
      final decoded = await decodeImageFromList(bytes);
      final ratio = decoded.width / decoded.height;
      decoded.dispose();
      if (!mounted) return;
      final rect = await Navigator.of(context).push<Rect>(
        MaterialPageRoute(
          builder: (_) => ScanCropPage(
            bytes: bytes,
            aspectRatio: ratio,
            initial: _crops[page.path] ?? const Rect.fromLTRB(0, 0, 1, 1),
          ),
        ),
      );
      if (rect != null && mounted) setState(() => _crops[page.path] = rect);
    } catch (_) {
      if (mounted) {
        AppAnnouncementBar.show(
          context,
          message: AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    }
  }

  Widget _preview(ScanPage page) {
    final rotation = _rotations[page.path] ?? 0;
    final crop = _crops[page.path];
    final grayscale = _grayscale.contains(page.path);
    final key = '${page.path}:$rotation:$crop:$grayscale';
    _previews.removeWhere(
      (old, _) => old.startsWith('${page.path}:') && old != key,
    );
    final future = _previews.putIfAbsent(
      key,
      () => _transformedImage(page, maxDimension: 240),
    );
    return SizedBox(
      width: 72,
      height: 92,
      child: FutureBuilder<Uint8List>(
        future: future,
        builder: (context, snapshot) => snapshot.hasData
            ? Image.memory(snapshot.data!, fit: BoxFit.contain)
            : const AppIconifyMaterial(Icons.image_outlined),
      ),
    );
  }
}

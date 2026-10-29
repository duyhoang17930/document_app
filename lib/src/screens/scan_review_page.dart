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

enum _ScanPageAction { crop, colorFilter, rotate, delete }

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

  Future<void> _showPageActions(int index) async {
    final l10n = AppLocalizations.of(context);
    final action = await showModalBottomSheet<_ScanPageAction>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: .26),
      builder: (sheetContext) => AppActionSheet(
        title: l10n.scanPageCount(index + 1),
        separateDestructiveActions: false,
        actions: [
          AppSheetAction(
            icon: Icons.crop_outlined,
            label: l10n.uiCrop,
            onTap: () => Navigator.pop(sheetContext, _ScanPageAction.crop),
          ),
          AppSheetAction(
            icon: Icons.filter_b_and_w_outlined,
            label: l10n.uiColorFilter,
            onTap: () =>
                Navigator.pop(sheetContext, _ScanPageAction.colorFilter),
          ),
          AppSheetAction(
            icon: Icons.rotate_right_outlined,
            label: l10n.uiRotate,
            onTap: () => Navigator.pop(sheetContext, _ScanPageAction.rotate),
          ),
          AppSheetAction(
            icon: Icons.delete_outline,
            label: l10n.editorDelete,
            destructive: true,
            onTap: () => Navigator.pop(sheetContext, _ScanPageAction.delete),
          ),
        ],
      ),
    );
    if (action == null || !mounted) return;
    switch (action) {
      case _ScanPageAction.crop:
        await _crop(_pages[index]);
        break;
      case _ScanPageAction.colorFilter:
        setState(() => _toggle(_grayscale, _pages[index].path));
        break;
      case _ScanPageAction.rotate:
        final path = _pages[index].path;
        setState(() {
          _rotations[path] = ((_rotations[path] ?? 0) + 1) % 4;
          _crops.remove(path);
        });
        break;
      case _ScanPageAction.delete:
        setState(() => _pages.removeAt(index));
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final textScale = media.textScaler.scale(14) / 14;
    final expandedToolbar =
        textScale >= 1.5 || (media.size.width < 380 && textScale >= 1.2);
    final l10n = AppLocalizations.of(context);
    final canRunActions = !_exporting && _pages.isNotEmpty;
    final scheme = Theme.of(context).colorScheme;
    final actionButtons = LayoutBuilder(
      builder: (context, constraints) {
        final stackButtons =
            textScale >= 1.5 ||
            constraints.maxWidth < 360 ||
            (constraints.maxWidth < 420 && textScale >= 1.2);
        final runOcrButton = OutlinedButton.icon(
          onPressed: canRunActions ? _runOcr : null,
          style: OutlinedButton.styleFrom(
            foregroundColor: canRunActions
                ? AppTheme.actionBlue
                : scheme.onSurfaceVariant,
            side: BorderSide(
              color: canRunActions
                  ? AppTheme.actionBlue
                  : scheme.outlineVariant,
            ),
            minimumSize: const Size.fromHeight(48),
          ),
          icon: AppIconifyMaterial(
            Icons.text_snippet_outlined,
            color: canRunActions
                ? AppTheme.actionBlue
                : scheme.onSurfaceVariant,
          ),
          label: Text(l10n.uiRunOCR),
        );
        final exportButton = FilledButton.icon(
          onPressed: canRunActions ? _export : null,
          style: FilledButton.styleFrom(
            backgroundColor: AppTheme.actionBlue,
            foregroundColor: scheme.onPrimary,
            disabledBackgroundColor: scheme.surfaceContainerHighest,
            disabledForegroundColor: scheme.onSurfaceVariant,
            minimumSize: const Size.fromHeight(48),
          ),
          icon: _exporting
              ? SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: canRunActions
                        ? scheme.onPrimary
                        : scheme.onSurfaceVariant,
                  ),
                )
              : AppIconifyMaterial(
                  Icons.picture_as_pdf_outlined,
                  color: canRunActions
                      ? scheme.onPrimary
                      : scheme.onSurfaceVariant,
                ),
          label: Text(l10n.uiExportPDF),
        );
        if (stackButtons) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              runOcrButton,
              const SizedBox(height: AppSpacing.sm),
              exportButton,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: runOcrButton),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: exportButton),
          ],
        );
      },
    );
    return Scaffold(
      appBar: _ScanReviewAppBar(
        title: l10n.scanPageCount(_pages.length),
        cancelLabel: l10n.cancel,
        doneLabel: l10n.done,
        expanded: expandedToolbar,
        onCancel: () => context.pop(),
        onDone: canRunActions ? _export : null,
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
          child: actionButtons,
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

class _ScanReviewAppBar extends StatelessWidget implements PreferredSizeWidget {
  const _ScanReviewAppBar({
    required this.title,
    required this.cancelLabel,
    required this.doneLabel,
    required this.expanded,
    required this.onCancel,
    required this.onDone,
  });

  final String title;
  final String cancelLabel;
  final String doneLabel;
  final bool expanded;
  final VoidCallback onCancel;
  final VoidCallback? onDone;

  @override
  Size get preferredSize => Size.fromHeight(expanded ? 108 : kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cancel = _ScanReviewToolbarAction(
      label: cancelLabel,
      onPressed: onCancel,
      alignment: Alignment.centerLeft,
    );
    final done = _ScanReviewToolbarAction(
      label: doneLabel,
      onPressed: onDone,
      alignment: Alignment.centerRight,
    );
    final pageCount = Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
    );

    return AppBar(
      toolbarHeight: preferredSize.height,
      leadingWidth: 0,
      leading: const SizedBox.shrink(),
      titleSpacing: 8,
      title: expanded
          ? Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(child: cancel),
                    done,
                  ],
                ),
                const SizedBox(height: 2),
                SizedBox(width: double.infinity, child: pageCount),
              ],
            )
          : Row(
              children: [
                cancel,
                const SizedBox(width: AppSpacing.xs),
                Expanded(child: pageCount),
                done,
              ],
            ),
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
    );
  }
}

class _ScanReviewToolbarAction extends StatelessWidget {
  const _ScanReviewToolbarAction({
    required this.label,
    required this.onPressed,
    required this.alignment,
  });

  final String label;
  final VoidCallback? onPressed;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) => Align(
    alignment: alignment,
    child: TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: AppTheme.actionBlue,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      child: Text(label, maxLines: 1, softWrap: false),
    ),
  );
}

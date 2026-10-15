import '../l10n/app_localizations.dart';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/scan/engine_scan.dart';

import 'scan_ocr_page.dart';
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
  final Set<String> _cropped = <String>{};
  final Map<String, int> _rotations = <String, int>{};
  bool _exporting = false;

  Future<void> _export() async {
    if (_pages.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    try {
      final images = await _transformedImages();
      final bytes = await const DefaultImageToPdfService().convert(images);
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
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<List<Uint8List>> _transformedImages() async {
    final images = <Uint8List>[];
    for (final page in _pages) {
      images.add(
        const ScanImageTransformer().transform(
          await File(page.path).readAsBytes(),
          rotationQuarterTurns: _rotations[page.path] ?? 0,
          grayscale: _grayscale.contains(page.path),
          crop: _cropped.contains(page.path),
        ),
      );
    }
    return images;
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
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _showPageActions(int index) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.crop_outlined),
              title: Text(AppLocalizations.of(context).uiCrop),
              onTap: () {
                Navigator.pop(context);
                setState(() => _toggle(_cropped, _pages[index].path));
              },
            ),
            ListTile(
              leading: const Icon(Icons.tune_outlined),
              title: Text(AppLocalizations.of(context).uiColorFilter),
              onTap: () {
                Navigator.pop(context);
                setState(() => _toggle(_grayscale, _pages[index].path));
              },
            ),
            ListTile(
              leading: const Icon(Icons.rotate_right_outlined),
              title: Text(AppLocalizations.of(context).uiRotate),
              onTap: () {
                Navigator.pop(context);
                final path = _pages[index].path;
                setState(() {
                  _rotations[path] = ((_rotations[path] ?? 0) + 1) % 4;
                });
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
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
    return Scaffold(
      appBar: AppBar(
        title: Text('${_pages.length} pages'),
        leading: TextButton(
          onPressed: () => context.pop(),
          child: Text(AppLocalizations.of(context).cancel),
        ),
        actions: [
          TextButton(
            onPressed: _exporting || _pages.isEmpty ? null : _export,
            child: Text(AppLocalizations.of(context).done),
          ),
        ],
      ),
      body: _pages.isEmpty
          ? const Center(child: Text('No scan pages.'))
          : ReorderableListView.builder(
              padding: const EdgeInsets.all(AppSpacing.lg),
              itemCount: _pages.length,
              onReorder: (oldIndex, newIndex) => setState(() {
                if (newIndex > oldIndex) newIndex -= 1;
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
                      icon: const Icon(Icons.more_horiz),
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
                  icon: const Icon(Icons.text_snippet_outlined),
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
                      : const Icon(Icons.picture_as_pdf_outlined),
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

  Widget _preview(ScanPage page) {
    Widget image = Image.file(File(page.path), fit: BoxFit.cover);
    if (_grayscale.contains(page.path)) {
      image = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ]),
        child: image,
      );
    }
    if (_cropped.contains(page.path)) {
      image = ClipRect(
        child: Align(widthFactor: 0.9, heightFactor: 0.9, child: image),
      );
    }
    return SizedBox(
      width: 72,
      height: 92,
      child: Transform.rotate(
        angle: (_rotations[page.path] ?? 0) * 1.5708,
        child: image,
      ),
    );
  }
}

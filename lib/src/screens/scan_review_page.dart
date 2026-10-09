import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/scan/engine_scan.dart';

import '../services/local_document_library.dart';

class ScanReviewPage extends StatefulWidget {
  const ScanReviewPage({required this.pages, super.key});

  final List<ScanPage> pages;

  @override
  State<ScanReviewPage> createState() => _ScanReviewPageState();
}

class _ScanReviewPageState extends State<ScanReviewPage> {
  late final List<ScanPage> _pages = [...widget.pages];
  bool _exporting = false;

  Future<void> _export() async {
    if (_pages.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    try {
      final service = await LocalDocumentLibrary.instance.initialize();
      if (service == null) throw StateError('Local storage is unavailable.');
      final images = [
        for (final page in _pages) await File(page.path).readAsBytes(),
      ];
      final bytes = await const DefaultImageToPdfService().convert(images);
      final item = await service.importBytes(
        bytes: bytes,
        name: 'Scan-${DateTime.now().millisecondsSinceEpoch}.pdf',
      );
      await LocalDocumentLibrary.instance.repository.save(item);
      await LocalDocumentLibrary.instance.persistMetadata();
      if (mounted) {
        context.pushReplacement('/result', extra: item);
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

  void _showPageActions(int index) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.crop_outlined),
              title: const Text('Crop'),
              onTap: () => _showMessage(
                'Crop is ready for the next scanner capability increment.',
              ),
            ),
            ListTile(
              leading: const Icon(Icons.tune_outlined),
              title: const Text('Color filter'),
              onTap: () => _showMessage(
                'Color filters are ready for the next scanner capability increment.',
              ),
            ),
            ListTile(
              leading: const Icon(Icons.rotate_right_outlined),
              title: const Text('Rotate'),
              onTap: () => _showMessage(
                'Rotate is ready for the next scanner capability increment.',
              ),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text('Delete', style: TextStyle(color: Colors.red)),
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

  void _showMessage(String message) {
    Navigator.pop(context);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${_pages.length} pages'),
        leading: TextButton(
          onPressed: () => context.pop(),
          child: const Text('Cancel'),
        ),
        actions: [
          TextButton(
            onPressed: _exporting || _pages.isEmpty ? null : _export,
            child: const Text('Done'),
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
                    leading: SizedBox(
                      width: 72,
                      height: 92,
                      child: Image.file(File(page.path), fit: BoxFit.cover),
                    ),
                    title: Text('Page ${index + 1}'),
                    subtitle: const Text('Drag to reorder'),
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
          child: FilledButton.icon(
            onPressed: _exporting || _pages.isEmpty ? null : _export,
            icon: _exporting
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Export PDF'),
          ),
        ),
      ),
    );
  }
}

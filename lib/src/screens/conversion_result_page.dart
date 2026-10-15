import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';

import 'app_pages.dart';

class ConversionResultPage extends StatelessWidget {
  const ConversionResultPage({required this.item, super.key});

  final FileItem item;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Conversion complete'),
        leading: IconButton(
          tooltip: 'Close',
          onPressed: () => context.go('/tools'),
          icon: const Icon(Icons.close),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Row(
            children: [
              Icon(Icons.check_circle, color: Colors.green.shade600, size: 30),
              const SizedBox(width: AppSpacing.sm),
              const Text(
                'Conversion complete!',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                children: [
                  _ResultThumbnail(item: item),
                  const SizedBox(height: AppSpacing.md),
                  Text(item.name, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
                  Text('${item.sizeBytes} bytes'),
                  const SizedBox(height: AppSpacing.lg),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => context.push('/editor', extra: item),
                      child: const Text('Open'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Text('PDF tools', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: AppSpacing.sm),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 3,
            mainAxisSpacing: AppSpacing.sm,
            crossAxisSpacing: AppSpacing.sm,
            childAspectRatio: 1.1,
            children: [
              _SuggestedTool(
                icon: Icons.edit_note_outlined,
                label: 'Annotate',
                onTap: () => context.push(
                  '/tool-input',
                  extra: const ToolInputArgs(action: 'annotate', label: 'Annotate'),
                ),
              ),
              _SuggestedTool(
                icon: Icons.draw_outlined,
                label: 'Sign',
                onTap: () => context.push(
                  '/tool-input',
                  extra: const ToolInputArgs(action: 'sign', label: 'Sign'),
                ),
              ),
              _SuggestedTool(
                icon: Icons.print_outlined,
                label: 'Print',
                onTap: () => _print(context),
              ),
              _SuggestedTool(
                icon: Icons.ios_share_outlined,
                label: 'Share',
                onTap: () => _share(context),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _print(BuildContext context) async {
    final location = item.location;
    if (location is! SandboxLocation) return;
    final bytes = await File(location.path).readAsBytes();
    await Printing.layoutPdf(onLayout: (_) async => bytes);
  }

  Future<void> _share(BuildContext context) async {
    final location = item.location;
    if (location is! SandboxLocation) return;
    await Printing.sharePdf(
      bytes: await File(location.path).readAsBytes(),
      filename: item.name,
    );
  }
}

class _ResultThumbnail extends StatelessWidget {
  const _ResultThumbnail({required this.item});

  final FileItem item;

  @override
  Widget build(BuildContext context) {
    final location = item.location;
    if (item.type == DocumentFileType.image && location is SandboxLocation) {
      return SizedBox(height: 180, child: Image.file(File(location.path), fit: BoxFit.contain));
    }
    return const Icon(Icons.picture_as_pdf_outlined, size: 96, color: Colors.red);
  }
}

class _SuggestedTool extends StatelessWidget {
  const _SuggestedTool({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: AppRadius.card,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [Icon(icon), const SizedBox(height: AppSpacing.xs), Text(label)],
        ),
      ),
    );
  }
}

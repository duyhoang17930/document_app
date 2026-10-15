part of 'app_pages.dart';

class ToolsPage extends StatefulWidget {
  const ToolsPage({super.key});

  @override
  State<ToolsPage> createState() => _ToolsPageState();
}

class _ToolsPageState extends State<ToolsPage> {
  bool _busy = false;
  String _toolFilter = 'All Tools';

  Future<void> _run(String action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final library = LocalDocumentLibrary.instance;
      final service = await library.initialize();
      if (service == null) throw StateError('Local storage is unavailable.');
      final now = DateTime.now();
      final String name;
      final List<int> bytes;
      switch (action) {
        case 'scan':
          final pages = await const CunningScannerService().scan();
          if (pages.isEmpty) return;
          if (mounted) context.push('/scan-review', extra: pages);
          return;
        case 'createPdf':
          bytes = await const DefaultPdfExportService().createBlankDocument(
            title: 'DocumentApp PDF',
          );
          name = 'Document-${now.millisecondsSinceEpoch}.pdf';
        default:
          _showUnsupported(action);
          return;
      }
      if (action == 'createPdf') {
        if (mounted) {
          await context.push(
            '/tool-preview',
            extra: ToolOutputDraft(
              primary: ToolOutputPart(
                bytes: Uint8List.fromList(bytes),
                type: DocumentFileType.pdf,
                name: name,
              ),
            ),
          );
        }
        return;
      }
      final item = await service.importBytes(bytes: bytes, name: name);
      await library.repository.save(item);
      if (mounted) context.push('/result', extra: item);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not complete this action: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showUnsupported(String action) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$action is not available offline yet.')),
    );
  }

  void _openTool(_ToolSpec tool) {
    if (tool.action == 'scan' || tool.action == 'createPdf') {
      _run(tool.action);
      return;
    }
    context.push(
      '/tool-input',
      extra: ToolInputArgs(action: tool.action, label: tool.label),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tools = [
      _ToolSpec(
        Icons.description_outlined,
        'Word to PDF',
        'wordToPdf',
        DocumentSemanticColor.word,
        'Conversion',
      ),
      _ToolSpec(
        Icons.table_chart_outlined,
        'Excel to PDF',
        'excelToPdf',
        DocumentSemanticColor.sheet,
        'Conversion',
      ),
      _ToolSpec(
        Icons.slideshow_outlined,
        'PPT to PDF',
        'pptToPdf',
        DocumentSemanticColor.slide,
        'Conversion',
      ),
      _ToolSpec(
        Icons.picture_as_pdf_outlined,
        'PDF to Word',
        'pdfToWord',
        DocumentSemanticColor.pdf,
        'Conversion',
      ),
      _ToolSpec(
        Icons.image_outlined,
        'PDF to image',
        'pdfToImage',
        DocumentSemanticColor.image,
        'Conversion',
      ),
      _ToolSpec(
        Icons.photo_library_outlined,
        'Images to PDF',
        'imageToPdf',
        DocumentSemanticColor.image,
        'Conversion',
      ),
      _ToolSpec(
        Icons.document_scanner_outlined,
        l10n.scanDocument,
        'scan',
        DocumentSemanticColor.image,
        'PDF Tools',
      ),
      _ToolSpec(
        Icons.edit_note_outlined,
        'Annotate',
        'annotate',
        DocumentSemanticColor.pdf,
        'PDF Tools',
      ),
      _ToolSpec(
        Icons.draw_outlined,
        'Sign',
        'sign',
        DocumentSemanticColor.slide,
        'PDF Tools',
      ),
      _ToolSpec(
        Icons.merge_type_outlined,
        'Merge PDF',
        'merge',
        DocumentSemanticColor.pdf,
        'PDF Tools',
      ),
      _ToolSpec(
        Icons.call_split_outlined,
        'Split PDF',
        'split',
        DocumentSemanticColor.pdf,
        'PDF Tools',
      ),
      _ToolSpec(
        Icons.lock_outline,
        'Lock PDF',
        'lock',
        DocumentSemanticColor.sheet,
        'PDF Tools',
      ),
      _ToolSpec(
        Icons.lock_open_outlined,
        'Unlock PDF',
        'unlock',
        DocumentSemanticColor.slide,
        'PDF Tools',
      ),
      _ToolSpec(
        Icons.print_outlined,
        l10n.printTool,
        'print',
        DocumentSemanticColor.sheet,
        'Other Tools',
      ),
      _ToolSpec(
        Icons.ios_share_outlined,
        l10n.shareTool,
        'share',
        DocumentSemanticColor.slide,
        'Other Tools',
      ),
      _ToolSpec(
        Icons.archive_outlined,
        'Compress files',
        'compress',
        DocumentSemanticColor.sheet,
        'Other Tools',
      ),
      _ToolSpec(
        Icons.text_snippet_outlined,
        'OCR image/PDF',
        'ocr',
        DocumentSemanticColor.image,
        'Other Tools',
      ),
    ];
    final groups = ['Conversion', 'PDF Tools', 'Other Tools'];
    final visibleTools = tools
        .where(
          (tool) => _toolFilter == 'All Tools' || tool.group == _toolFilter,
        )
        .toList();
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final filter in ['All Tools', ...groups])
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.sm),
                  child: ChoiceChip(
                    label: Text(filter),
                    selected: _toolFilter == filter,
                    onSelected: (_) => setState(() => _toolFilter = filter),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        for (final group in groups)
          if (_toolFilter == 'All Tools' || _toolFilter == group) ...[
            Text(group, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.sm),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 180,
                mainAxisExtent: 135,
                crossAxisSpacing: AppSpacing.md,
                mainAxisSpacing: AppSpacing.md,
              ),
              itemCount: visibleTools
                  .where((tool) => tool.group == group)
                  .length,
              itemBuilder: (context, index) {
                final groupTools = visibleTools
                    .where((tool) => tool.group == group)
                    .toList();
                final tool = groupTools[index];
                return Card(
                  child: InkWell(
                    borderRadius: AppRadius.card,
                    onTap: () {
                      _openTool(tool);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _ColoredIcon(
                            icon: tool.icon,
                            color: tool.color.resolve(
                              Theme.of(context).colorScheme,
                            ),
                          ),
                          Text(
                            tool.label,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
      ],
    );
  }
}

final class ToolInputArgs {
  const ToolInputArgs({required this.action, required this.label});

  final String action;
  final String label;
}

part of 'app_pages.dart';

class ToolsPage extends StatefulWidget {
  const ToolsPage({super.key});

  @override
  State<ToolsPage> createState() => _ToolsPageState();
}

class _ToolsPageState extends State<ToolsPage> {
  final _scrollController = ScrollController();
  final _scrollRegistration = TabScrollRegistration(2);
  bool _busy = false;

  @override
  void dispose() {
    _scrollRegistration.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _openTool(_ToolSpec tool) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _launchTool(context, tool);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    _scrollRegistration.update(context, _scrollController);
    final l10n = AppLocalizations.of(context);
    final tools = _toolSpecs(l10n);
    final groupLabels = {
      'Conversion': l10n.conversion,
      'PDF Tools': l10n.pdfTools,
      'Other Tools': l10n.otherTools,
    };
    final groups = ['Conversion', 'PDF Tools', 'Other Tools'];
    return ListView(
      key: const PageStorageKey<String>('tools-root-scroll'),
      controller: _scrollController,
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        _ToolsPageHeader(label: l10n.tools),
        const SizedBox(height: 14),
        for (final group in groups)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: _ToolsCategoryCard(
              title: groupLabels[group]!,
              tools: tools.where((tool) => tool.group == group).toList(),
              onOpen: _openTool,
            ),
          ),
      ],
    );
  }
}

class _ToolsPageHeader extends StatelessWidget {
  const _ToolsPageHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 112,
      child: Stack(
        children: [
          Positioned(
            left: 18,
            top: 71,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: AppTypography.displayFamily,
                fontFamilyFallback: AppTypography.fallbackFamilies,
                color: scheme.onSurface,
                fontSize: 32,
                fontWeight: FontWeight.w700,
                height: 37 / 32,
              ),
            ),
          ),
          Positioned(
            top: 22,
            right: 8,
            child: _PageSettingsButton(
              label: AppLocalizations.of(context).settings,
              onPressed: () => context.push('/settings'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ToolsCategoryCard extends StatelessWidget {
  const _ToolsCategoryCard({
    required this.title,
    required this.tools,
    required this.onOpen,
  });

  final String title;
  final List<_ToolSpec> tools;
  final ValueChanged<_ToolSpec> onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppLowerPerimeterBorder(
      color: OfficeAppColors.of(context).accentBorder,
      radius: 20,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(15, 16, 15, 16),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.all(Radius.circular(20)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontFamily: AppTypography.textFamily,
                fontFamilyFallback: AppTypography.fallbackFamilies,
                color: scheme.onSurface,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, constraints) {
                final scale = MediaQuery.textScalerOf(context).scale(1);
                final columns = scale >= 1.8 || constraints.maxWidth < 200
                    ? 2
                    : (constraints.maxWidth < 272 || scale >= 1.35 ? 3 : 4);
                const spacing = 8.0;
                final itemWidth =
                    (constraints.maxWidth - spacing * (columns - 1)) / columns;
                return Wrap(
                  spacing: spacing,
                  runSpacing: 12,
                  children: [
                    for (final tool in tools)
                      SizedBox(
                        width: itemWidth,
                        child: _ToolsCategoryItem(
                          tool: tool,
                          onTap: () => onOpen(tool),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolsCategoryItem extends StatelessWidget {
  const _ToolsCategoryItem({required this.tool, required this.onTap});

  final _ToolSpec tool;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFF5F5F5),
                borderRadius: BorderRadius.all(Radius.circular(16)),
                boxShadow: [
                  BoxShadow(
                    color: scheme.onSurface.withValues(alpha: 0.08),
                    blurRadius: 10,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: _WordOfficeToolIcon(tool: tool, size: 35),
            ),
            const SizedBox(height: 8),
            Text(
              tool.label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.textFamily,
                fontFamilyFallback: AppTypography.fallbackFamilies,
                color: scheme.onSurface,
                fontSize: 12.5,
                fontWeight: FontWeight.w400,
                height: 1.15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class ToolInputArgs {
  const ToolInputArgs({
    required this.action,
    required this.label,
    this.initialFile,
  });

  final String action;
  final String label;
  final FileItem? initialFile;
}

List<_ToolSpec> _toolSpecs(AppLocalizations l10n) => [
  _ToolSpec(
    Icons.description_outlined,
    l10n.wordToPdf,
    'wordToPdf',
    DocumentSemanticColor.word,
    'Conversion',
  ),
  _ToolSpec(
    Icons.table_chart_outlined,
    l10n.excelToPdf,
    'excelToPdf',
    DocumentSemanticColor.sheet,
    'Conversion',
  ),
  _ToolSpec(
    Icons.slideshow_outlined,
    l10n.pptToPdf,
    'pptToPdf',
    DocumentSemanticColor.slide,
    'Conversion',
  ),
  _ToolSpec(
    Icons.picture_as_pdf_outlined,
    l10n.pdfToWord,
    'pdfToWord',
    DocumentSemanticColor.pdf,
    'Conversion',
  ),
  _ToolSpec(
    Icons.image_outlined,
    l10n.pdfToImage,
    'pdfToImage',
    DocumentSemanticColor.image,
    'Conversion',
  ),
  _ToolSpec(
    Icons.photo_library_outlined,
    l10n.imageToPdf,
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
    l10n.annotate,
    'annotate',
    DocumentSemanticColor.pdf,
    'PDF Tools',
  ),
  _ToolSpec(
    Icons.draw_outlined,
    l10n.sign,
    'sign',
    DocumentSemanticColor.slide,
    'PDF Tools',
  ),
  _ToolSpec(
    Icons.merge_type_outlined,
    l10n.mergePdf,
    'merge',
    DocumentSemanticColor.pdf,
    'PDF Tools',
  ),
  _ToolSpec(
    Icons.call_split_outlined,
    l10n.splitPdf,
    'split',
    DocumentSemanticColor.pdf,
    'PDF Tools',
  ),
  _ToolSpec(
    Icons.lock_outline,
    l10n.lockPdf,
    'lock',
    DocumentSemanticColor.sheet,
    'PDF Tools',
  ),
  _ToolSpec(
    Icons.lock_open_outlined,
    l10n.unlockPdf,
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
    l10n.compressFiles,
    'compress',
    DocumentSemanticColor.sheet,
    'Other Tools',
  ),
  _ToolSpec(
    Icons.text_snippet_outlined,
    l10n.ocrTool,
    'ocr',
    DocumentSemanticColor.image,
    'Other Tools',
  ),
];

Future<void> _launchTool(BuildContext context, _ToolSpec tool) async {
  try {
    await LocalDocumentLibrary.instance.recordToolUse(tool.action);
    if (!context.mounted) return;
    if (tool.action == 'scan') {
      final pages = await const CunningScannerService().scan();
      if (pages.isNotEmpty && context.mounted) {
        // The Tools branch stays mounted beneath pushed routes. Do not keep
        // its launch lock until that route is eventually popped: routes such
        // as the output screen can replace the stack with `go('/home')`,
        // leaving the original push future pending and the Tools page locked.
        unawaited(context.push('/scan-review', extra: pages));
      } else if (pages.isNotEmpty) {
        await CunningScannerService.disposePages(pages);
      }
    } else {
      unawaited(
        context.push(
          '/tool-input',
          extra: ToolInputArgs(action: tool.action, label: tool.label),
        ),
      );
    }
  } catch (_) {
    if (context.mounted) {
      AppAnnouncementBar.show(
        context,
        message: AppLocalizations.of(context).actionFailed,
        kind: AppAnnouncementKind.error,
      );
    }
  }
}

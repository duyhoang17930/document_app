part of 'app_pages.dart';

class ToolsPage extends StatefulWidget {
  const ToolsPage({super.key});

  @override
  State<ToolsPage> createState() => _ToolsPageState();
}

class _ToolsPageState extends State<ToolsPage> {
  bool _busy = false;
  String _toolFilter = 'All Tools';
  List<String> _recent = const [];

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    final recent = await LocalDocumentLibrary.instance.recentTools();
    if (mounted) setState(() => _recent = recent);
  }

  Future<void> _openTool(_ToolSpec tool) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _launchTool(context, tool);
      await _loadRecent();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tools = _toolSpecs(l10n);
    final groupLabels = {
      'Conversion': l10n.conversion,
      'PDF Tools': l10n.pdfTools,
      'Other Tools': l10n.otherTools,
    };
    final groups = ['Conversion', 'PDF Tools', 'Other Tools'];
    final visibleGroups = groups.where(
      (group) => _toolFilter == 'All Tools' || group == _toolFilter,
    );
    final actions = {
      ..._recent,
      'scan',
      'wordToPdf',
      'merge',
      'lock',
    }.take(4).toList();
    final quickTools = [
      for (final action in actions)
        ...tools.where((tool) => tool.action == action),
    ];
    final appColors = OfficeAppColors.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [appColors.backgroundStart, appColors.backgroundEnd],
        ),
      ),
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          0,
          0,
          0,
          115 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          _ToolsPageHeader(label: l10n.tools),
          const SizedBox(height: 4),
          _ToolsQuickActions(tools: quickTools, onOpen: _openTool),
          const SizedBox(height: 14),
          _ToolsFilterBar(
            selected: _toolFilter,
            labels: groupLabels,
            onSelected: (filter) => setState(() => _toolFilter = filter),
          ),
          const SizedBox(height: 14),
          for (final group in visibleGroups)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: _ToolsCategoryCard(
                title: groupLabels[group]!,
                tools: tools.where((tool) => tool.group == group).toList(),
                onOpen: _openTool,
              ),
            ),
        ],
      ),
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
      height: 88,
      child: Stack(
        children: [
          Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 18, bottom: 5),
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
          ),
          Positioned(
            top: 7,
            right: 18,
            child: IconButton(
              tooltip: AppLocalizations.of(context).settings,
              onPressed: () => context.go('/settings'),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
              visualDensity: VisualDensity.standard,
              color: scheme.onSurface,
              icon: const AppIconifyMaterial(AppIcons.settings, size: 19),
            ),
          ),
        ],
      ),
    );
  }
}

class _ToolsQuickActions extends StatelessWidget {
  const _ToolsQuickActions({required this.tools, required this.onOpen});

  final List<_ToolSpec> tools;
  final ValueChanged<_ToolSpec> onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 138,
      margin: const EdgeInsets.symmetric(horizontal: 14),
      padding: const EdgeInsets.fromLTRB(15, 15, 15, 0),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.all(Radius.circular(17)),
        border: Border(
          left: BorderSide(color: scheme.outlineVariant),
          right: BorderSide(color: scheme.outlineVariant),
          bottom: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 18,
            child: Row(
              children: [
                const AppIconifyMaterial(
                  Icons.grid_view_outlined,
                  assetPath: 'assets/icons/home/recent-tools.svg',
                  size: 14,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context).recentTools,
                    style: const TextStyle(
                      fontFamily: AppTypography.textFamily,
                      fontFamilyFallback: AppTypography.fallbackFamilies,
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      height: 16 / 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 84,
            child: Row(
              children: [
                for (var index = 0; index < tools.length; index++)
                  Expanded(
                    child: _ToolsQuickAction(
                      tool: tools[index],
                      onTap: () => onOpen(tools[index]),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ToolsQuickAction extends StatelessWidget {
  const _ToolsQuickAction({required this.tool, required this.onTap});

  final _ToolSpec tool;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: const BorderRadius.all(Radius.circular(11)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(
          children: [
            Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.all(Radius.circular(12)),
              ),
              child: _WordOfficeToolIcon(tool: tool, size: 35),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 28,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: 78,
                  child: Text(
                    tool.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppTypography.textFamily,
                      fontFamilyFallback: AppTypography.fallbackFamilies,
                      color: scheme.onSurface,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w400,
                      height: 14 / 12.5,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolsFilterBar extends StatelessWidget {
  const _ToolsFilterBar({
    required this.selected,
    required this.labels,
    required this.onSelected,
  });

  final String selected;
  final Map<String, String> labels;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final filters = ['All Tools', 'Conversion', 'PDF Tools', 'Other Tools'];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final filter in filters)
              Padding(
                padding: const EdgeInsets.only(right: 5),
                child: _ToolsFilterPill(
                  label: filter == 'All Tools' ? 'All Tools' : labels[filter]!,
                  selected: selected == filter,
                  onTap: () => onSelected(filter),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ToolsFilterPill extends StatelessWidget {
  const _ToolsFilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected ? scheme.primaryContainer : Colors.transparent,
      borderRadius: AppRadius.pill,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.pill,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.textFamily,
              fontFamilyFallback: AppTypography.fallbackFamilies,
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
              fontSize: 14,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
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
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final rowHeight = 46 + 8 + (30 * scale);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(15, 16, 15, 16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.all(Radius.circular(20)),
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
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
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: tools.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              crossAxisSpacing: 5,
              mainAxisSpacing: 16,
              mainAxisExtent: rowHeight,
            ),
            itemBuilder: (context, index) {
              final tool = tools[index];
              return _ToolsCategoryItem(tool: tool, onTap: () => onOpen(tool));
            },
          ),
        ],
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
          children: [
            Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.all(Radius.circular(12)),
              ),
              child: _WordOfficeToolIcon(tool: tool, size: 35),
            ),
            const SizedBox(height: 8),
            Text(
              tool.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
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
        await context.push('/scan-review', extra: pages);
      }
    } else {
      await context.push(
        '/tool-input',
        extra: ToolInputArgs(action: tool.action, label: tool.label),
      );
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).actionFailed)),
      );
    }
  }
}

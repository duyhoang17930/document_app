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

    return DecoratedBox(
      decoration: const BoxDecoration(color: Color(0xFFF8FAFF)),
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          115 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          _ToolsPageHeader(label: l10n.tools),
          const SizedBox(height: 12),
          _ToolsQuickActions(tools: quickTools, onOpen: _openTool),
          const SizedBox(height: 10),
          _ToolsFilterBar(
            selected: _toolFilter,
            labels: groupLabels,
            onSelected: (filter) => setState(() => _toolFilter = filter),
          ),
          const SizedBox(height: 10),
          for (final group in visibleGroups)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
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
    return SizedBox(
      height: 64,
      child: Stack(
        children: [
          Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 10, bottom: 4),
              child: Text(
                label,
                style: const TextStyle(
                  fontFamily: AppTypography.displayFamily,
                  fontFamilyFallback: AppTypography.fallbackFamilies,
                  color: Color(0xFF111111),
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                  letterSpacing: -0.55,
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: IconButton(
              tooltip: AppLocalizations.of(context).settings,
              onPressed: () => context.go('/settings'),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              visualDensity: VisualDensity.compact,
              color: const Color(0xFF262626),
              icon: const Icon(Icons.settings_outlined, size: 19),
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
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 11, 10, 9),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.all(Radius.circular(14)),
        border: Border(bottom: BorderSide(color: Color(0xFFD9EBFF))),
      ),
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
    );
  }
}

class _ToolsQuickAction extends StatelessWidget {
  const _ToolsQuickAction({required this.tool, required this.onTap});

  final _ToolSpec tool;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: const BorderRadius.all(Radius.circular(11)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Color(0xFFFAFAFA),
                borderRadius: BorderRadius.all(Radius.circular(10)),
              ),
              child: Icon(
                AppIcons.tool(tool.action, tool.icon),
                size: 25,
                color: _toolAccent(tool.action),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              tool.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF353535),
                fontSize: 10,
                height: 1.15,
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
    return SingleChildScrollView(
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
    return Material(
      color: selected ? const Color(0xFFD9EEFF) : Colors.transparent,
      borderRadius: AppRadius.pill,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.pill,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              color: selected
                  ? const Color(0xFF2588F8)
                  : const Color(0xFF4B4B4B),
              fontSize: 10,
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
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final rowHeight = 40 + 7 + (24 * scale);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(11, 12, 11, 13),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.all(Radius.circular(20)),
        border: Border(bottom: BorderSide(color: Color(0xFFD4E8FF))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Color(0xFF171717),
              fontSize: 13,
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
              mainAxisSpacing: 18,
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
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Color(0xFFFAFAFA),
                borderRadius: BorderRadius.all(Radius.circular(10)),
              ),
              child: Icon(
                AppIcons.tool(tool.action, tool.icon),
                size: 25,
                color: _toolAccent(tool.action),
              ),
            ),
            const SizedBox(height: 7),
            Text(
              tool.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF353535),
                fontSize: 10,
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

Color _toolAccent(String action) => switch (action) {
  'wordToPdf' => const Color(0xFF2676E8),
  'excelToPdf' => const Color(0xFF10B96C),
  'pptToPdf' => const Color(0xFFFF690B),
  'pdfToWord' || 'annotate' || 'merge' || 'split' => const Color(0xFFF0444D),
  'pdfToImage' || 'imageToPdf' || 'scan' || 'ocr' => const Color(0xFFFFB900),
  'sign' || 'unlock' => const Color(0xFF8745F8),
  'lock' => const Color(0xFFFFBD0A),
  'print' => const Color(0xFF2588F8),
  'share' => const Color(0xFF11BF7D),
  _ => const Color(0xFF2588F8),
};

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

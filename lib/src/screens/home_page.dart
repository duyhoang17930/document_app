part of 'app_pages.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<FileItem> _recent = const [];
  String _query = '';
  List<String> _recentTools = [];
  bool _openingTool = false;
  bool _favoritesOnly = false;
  bool _grid = false;
  DocumentFileType? _type;
  bool _selecting = false;
  final Set<String> _selected = <String>{};
  int _loadVersion = 0;

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    final version = ++_loadVersion;
    await LocalDocumentLibrary.instance.initialize();
    final recent = await LocalDocumentLibrary.instance.repository.list(
      query: _query,
      favoritesOnly: _favoritesOnly,
      type: _type,
    );
    final tools = await LocalDocumentLibrary.instance.recentTools();
    if (mounted && version == _loadVersion) {
      setState(() {
        _recent = recent;
        _recentTools = tools;
        _selected.retainAll(recent.map((f) => f.id));
      });
    }
  }

  Future<void> _openTool(_ToolSpec tool) async {
    if (_openingTool) return;
    setState(() => _openingTool = true);
    try {
      await _launchTool(context, tool);
      await _loadRecent();
    } finally {
      if (mounted) setState(() => _openingTool = false);
    }
  }

  Future<void> _open(FileItem item) async {
    await LocalDocumentLibrary.instance.markOpened(item);
    if (mounted) await context.push('/editor', extra: item);
    await _loadRecent();
  }

  Future<void> _toggleFavorite(FileItem item) async {
    await LocalDocumentLibrary.instance.repository.save(
      item.copyWith(isFavorite: !item.isFavorite),
    );
    await LocalDocumentLibrary.instance.persistMetadata();
    await _loadRecent();
  }

  Future<void> _delete(FileItem item) async {
    final service = LocalDocumentLibrary.instance.fileService;
    if (service != null) await service.delete(item);
    await LocalDocumentLibrary.instance.repository.delete(item.id);
    await LocalDocumentLibrary.instance.persistMetadata();
    await _loadRecent();
  }

  Future<void> _showFileMenu(FileItem item) async {
    await showLibraryFileActions(context, item);
    await _loadRecent();
  }

  Future<void> _showFilter() async {
    final result = await showModalBottomSheet<_FilterResult>(
      context: context,
      showDragHandle: true,
      builder: (context) => _FilterSheet(selected: _type),
    );
    if (!mounted || result == null) return;
    setState(() => _type = result.value);
    await _loadRecent();
  }

  void _toggleSelection(String id) {
    setState(() {
      if (!_selected.add(id)) _selected.remove(id);
    });
  }

  Future<void> _bulkDelete() async {
    if (!await _confirmFileDelete(context)) return;
    final items = _recent.where((item) => _selected.contains(item.id)).toList();
    for (final item in items) {
      await _delete(item);
    }
    if (mounted) setState(() => _selected.clear());
  }

  Future<void> _bulkPrint() async {
    final item = _recent.firstWhere(
      (item) =>
          _selected.contains(item.id) && item.type == DocumentFileType.pdf,
      orElse: () => FileItem(
        id: '',
        name: '',
        type: DocumentFileType.unknown,
        location: MissingLocation('none'),
        sizeBytes: 0,
        modifiedAt: DateTime.fromMillisecondsSinceEpoch(0),
      ),
    );
    if (item.id.isEmpty || item.location is! SandboxLocation) {
      _showMessage('Select a PDF to print.');
      return;
    }
    await Printing.layoutPdf(
      onLayout: (_) =>
          File((item.location as SandboxLocation).path).readAsBytes(),
    );
  }

  Future<void> _bulkShare() async {
    final item = _recent.firstWhere(
      (item) =>
          _selected.contains(item.id) && item.type == DocumentFileType.pdf,
      orElse: () => FileItem(
        id: '',
        name: '',
        type: DocumentFileType.unknown,
        location: MissingLocation('none'),
        sizeBytes: 0,
        modifiedAt: DateTime.fromMillisecondsSinceEpoch(0),
      ),
    );
    if (item.id.isEmpty || item.location is! SandboxLocation) {
      _showMessage('Select a PDF to share.');
      return;
    }
    await Printing.sharePdf(
      bytes: await File((item.location as SandboxLocation).path).readAsBytes(),
      filename: item.name,
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final selectedItems = _recent
        .where((f) => _selected.contains(f.id))
        .toList();
    final canOutput =
        selectedItems.length == 1 &&
        selectedItems.single.type == DocumentFileType.pdf;
    final bottomPadding = 79 + MediaQuery.viewPaddingOf(context).bottom;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF0F6FF), Color(0xFFF1FBFA), Colors.white],
          stops: [0, .45, .83],
        ),
      ),
      child: ListView(
        padding: EdgeInsets.only(bottom: bottomPadding),
        children: [
          _HomeHeader(
            title: l10n.workspaceTitle,
            onChanged: (value) {
              _query = value;
              _loadRecent();
            },
          ),
          _HomeRecentTools(
            recent: _recentTools,
            onViewAll: () => context.go('/tools'),
            onOpen: _openingTool ? null : _openTool,
          ),
          _HomeDocumentsSection(
            recent: _recent,
            favoritesOnly: _favoritesOnly,
            grid: _grid,
            selecting: _selecting,
            selected: _selected,
            canOutput: canOutput,
            onFavoritesChanged: (value) {
              setState(() => _favoritesOnly = value);
              _loadRecent();
            },
            onFilter: _showFilter,
            onToggleView: () => setState(() => _grid = !_grid),
            onToggleSelection: () => setState(() {
              _selecting = !_selecting;
              _selected.clear();
            }),
            onOpen: _open,
            onToggleSelectionForFile: _toggleSelection,
            onFavorite: _toggleFavorite,
            onMenu: _showFileMenu,
            onDelete: _bulkDelete,
            onPrint: _bulkPrint,
            onShare: _bulkShare,
          ),
        ],
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.title, required this.onChanged});

  final String title;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 197,
      child: Stack(
        children: [
          Positioned(
            top: 35,
            right: 20,
            child: Semantics(
              button: true,
              label: AppLocalizations.of(context).settings,
              child: InkWell(
                onTap: () => context.go('/settings'),
                borderRadius: BorderRadius.circular(10),
                child: const SizedBox(
                  width: 19,
                  height: 19,
                  child: Icon(
                    AppIcons.settings,
                    size: 19,
                    color: Color(0xFF232A2C),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 18,
            top: 71,
            child: Text(
              title,
              style: const TextStyle(
                fontFamily: AppTypography.displayFamily,
                fontFamilyFallback: AppTypography.fallbackFamilies,
                color: Color(0xFF050505),
                fontSize: 32,
                fontWeight: FontWeight.w700,
                height: 37 / 32,
              ),
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            top: 133,
            child: _HomeSearch(onChanged: onChanged),
          ),
        ],
      ),
    );
  }
}

class _HomeSearch extends StatelessWidget {
  const _HomeSearch({required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      padding: const EdgeInsets.only(left: 10, right: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFC7E7FF)),
        borderRadius: BorderRadius.circular(30),
        boxShadow: const [
          BoxShadow(
            color: Color(0x283A9AEB),
            blurRadius: 8,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(AppIcons.search, size: 16, color: Color(0xFFC2C5C7)),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              onChanged: onChanged,
              style: const TextStyle(fontSize: 14, color: Color(0xFF222222)),
              decoration: InputDecoration(
                hintText: AppLocalizations.of(context).search,
                hintStyle: const TextStyle(color: Color(0xFFC9C9C9)),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeRecentTools extends StatelessWidget {
  const _HomeRecentTools({
    required this.recent,
    required this.onViewAll,
    required this.onOpen,
  });

  final List<String> recent;
  final VoidCallback onViewAll;
  final ValueChanged<_ToolSpec>? onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tools = [
      for (final action in recent)
        ..._toolSpecs(l10n).where((tool) => tool.action == action),
    ].take(4).toList();
    return Container(
      height: 138,
      margin: const EdgeInsets.symmetric(horizontal: 14),
      padding: const EdgeInsets.fromLTRB(15, 15, 15, 0),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.all(Radius.circular(17)),
        border: Border(
          left: BorderSide(color: Color(0xFFD6ECFF)),
          right: BorderSide(color: Color(0xFFD6ECFF)),
          bottom: BorderSide(color: Color(0xFFD6ECFF)),
        ),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 18,
            child: Row(
              children: [
                const _HomeToolsSymbol(),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    l10n.recentTools,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      height: 16 / 14,
                    ),
                  ),
                ),
                InkWell(
                  onTap: onViewAll,
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 58,
                    height: 18,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        l10n.viewAll,
                        style: const TextStyle(
                          color: Color(0xFF278BFA),
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                          height: 16 / 14,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (tools.isEmpty)
            SizedBox(
              height: 78,
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    l10n.noRecentTools,
                    style: const TextStyle(
                      color: Color(0xFFB9B9B9),
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            )
          else
            SizedBox(
              height: 84,
              child: ClipRect(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final tool in tools)
                      SizedBox(
                        width: 78,
                        child: _HomeToolShortcut(
                          tool: tool,
                          onTap: onOpen == null ? null : () => onOpen!(tool),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _HomeToolShortcut extends StatelessWidget {
  const _HomeToolShortcut({required this.tool, required this.onTap});

  final _ToolSpec tool;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(15),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(
          children: [
            Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFF8F8F8),
                borderRadius: BorderRadius.circular(12),
              ),
              child: _HomeToolGlyph(tool: tool),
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
                    style: const TextStyle(
                      color: Color(0xFF333333),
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

class _HomeToolGlyph extends StatelessWidget {
  const _HomeToolGlyph({required this.tool});

  final _ToolSpec tool;

  @override
  Widget build(BuildContext context) {
    final color = tool.color.resolve(Theme.of(context).colorScheme);
    return switch (tool.action) {
      'wordToPdf' => _HomeWordGlyph(color: color),
      'merge' => _HomeMergeGlyph(color: color),
      'lock' => _HomeLockGlyph(color: color),
      'scan' ||
      'ocr' => Icon(Icons.document_scanner_rounded, size: 32, color: color),
      _ => Icon(AppIcons.tool(tool.action, tool.icon), size: 31, color: color),
    };
  }
}

class _HomeWordGlyph extends StatelessWidget {
  const _HomeWordGlyph({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 32,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 1,
            bottom: 1,
            child: Icon(Icons.description_rounded, size: 29, color: color),
          ),
        ],
      ),
    );
  }
}

class _HomeMergeGlyph extends StatelessWidget {
  const _HomeMergeGlyph({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 32,
      child: Stack(
        children: [
          Positioned(
            left: 2,
            top: 3,
            child: Icon(
              Icons.description_rounded,
              size: 28,
              color: color.withValues(alpha: .72),
            ),
          ),
          Positioned(
            right: 1,
            bottom: 2,
            child: Icon(Icons.description_rounded, size: 28, color: color),
          ),
          Positioned(
            right: 7,
            top: 9,
            child: Icon(
              Icons.call_merge_rounded,
              size: 13,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeLockGlyph extends StatelessWidget {
  const _HomeLockGlyph({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 32,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.lock_rounded, size: 32, color: color),
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Icon(Icons.check_rounded, size: 13, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

class _HomeToolsSymbol extends StatelessWidget {
  const _HomeToolsSymbol();

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFF278BFA);
    return SizedBox(
      width: 14,
      height: 14,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _HomeToolsSquare(color: color),
              _HomeToolsSquare(color: color),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _HomeToolsSquare(color: color),
              _HomeToolsSquare(color: color),
            ],
          ),
        ],
      ),
    );
  }
}

class _HomeToolsSquare extends StatelessWidget {
  const _HomeToolsSquare({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(1),
      ),
      child: const SizedBox(width: 4.5, height: 4.5),
    );
  }
}

class _HomeDocumentsSection extends ConsumerWidget {
  const _HomeDocumentsSection({
    required this.recent,
    required this.favoritesOnly,
    required this.grid,
    required this.selecting,
    required this.selected,
    required this.canOutput,
    required this.onFavoritesChanged,
    required this.onFilter,
    required this.onToggleView,
    required this.onToggleSelection,
    required this.onOpen,
    required this.onToggleSelectionForFile,
    required this.onFavorite,
    required this.onMenu,
    required this.onDelete,
    required this.onPrint,
    required this.onShare,
  });

  final List<FileItem> recent;
  final bool favoritesOnly;
  final bool grid;
  final bool selecting;
  final Set<String> selected;
  final bool canOutput;
  final ValueChanged<bool> onFavoritesChanged;
  final VoidCallback onFilter;
  final VoidCallback onToggleView;
  final VoidCallback onToggleSelection;
  final ValueChanged<FileItem> onOpen;
  final ValueChanged<String> onToggleSelectionForFile;
  final ValueChanged<FileItem> onFavorite;
  final ValueChanged<FileItem> onMenu;
  final VoidCallback onDelete;
  final VoidCallback onPrint;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      height: 428,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 14,
            top: 20,
            child: Container(
              width: 180,
              height: 36,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: const Color(0xFFE5F3FF),
                borderRadius: BorderRadius.circular(30),
              ),
              child: Row(
                children: [
                  _HomeSegment(
                    label: l10n.recent,
                    width: 88,
                    active: !favoritesOnly,
                    onTap: () => onFavoritesChanged(false),
                  ),
                  _HomeSegment(
                    label: l10n.favorites,
                    width: 86,
                    active: favoritesOnly,
                    onTap: () => onFavoritesChanged(true),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 265,
            top: 29,
            child: _HomeToolbarButton(
              tooltip: l10n.filter,
              icon: Icons.tune_rounded,
              size: 17,
              onTap: onFilter,
            ),
          ),
          Positioned(
            left: 313,
            top: 30,
            child: _HomeToolbarButton(
              tooltip: l10n.toggleView,
              icon: grid ? Icons.view_list_outlined : Icons.grid_view_outlined,
              size: 14,
              onTap: onToggleView,
            ),
          ),
          Positioned(
            left: 359,
            top: 30,
            child: _HomeToolbarButton(
              tooltip: l10n.select,
              icon: selecting
                  ? Icons.check_box_rounded
                  : Icons.check_box_outline_blank_rounded,
              size: 16,
              onTap: onToggleSelection,
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 71,
            height: 357,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Stack(
                children: [
                  Positioned(
                    left: 14,
                    top: 28,
                    child: Text(
                      l10n.recentDocuments,
                      style: const TextStyle(
                        color: Color(0xFFC7C7C7),
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        height: 14 / 12,
                      ),
                    ),
                  ),
                  if (recent.isEmpty)
                    Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: AppEmptyState(
                          icon: AppIcons.document(
                            DocumentSemanticColor.unknown,
                          ),
                          title: l10n.recentDocuments,
                          message: l10n.noRecentDocuments,
                        ),
                      ),
                    ),
                  if (grid && recent.isNotEmpty)
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 58, 14, 20),
                        child: GridView.builder(
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 200,
                                mainAxisExtent: 190,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                              ),
                          itemCount: recent.length,
                          itemBuilder: (context, index) {
                            final item = recent[index];
                            return _FileGridCard(
                              item: item,
                              selected: selected.contains(item.id),
                              selecting: selecting,
                              onTap: () => selecting
                                  ? onToggleSelectionForFile(item.id)
                                  : onOpen(item),
                              onFavorite: () => onFavorite(item),
                              onMenu: () => onMenu(item),
                            );
                          },
                        ),
                      ),
                    ),
                  if (!grid && recent.isNotEmpty)
                    for (
                      var index = 0;
                      index < recent.length && index < 4;
                      index++
                    )
                      Positioned(
                        left: 14,
                        top: 59 + (index * 75),
                        child: SizedBox(
                          width: 372,
                          height: 65,
                          child: _HomeDocumentRow(
                            item: recent[index],
                            selected: selected.contains(recent[index].id),
                            selecting: selecting,
                            onTap: () => selecting
                                ? onToggleSelectionForFile(recent[index].id)
                                : onOpen(recent[index]),
                            onFavorite: () => onFavorite(recent[index]),
                            onMenu: () => onMenu(recent[index]),
                          ),
                        ),
                      ),
                  if (!grid && selecting && selected.isNotEmpty)
                    Positioned(
                      left: 14,
                      right: 14,
                      top: 350,
                      child: _HomeBulkActions(
                        count: selected.length,
                        canOutput: canOutput,
                        onDelete: onDelete,
                        onPrint: onPrint,
                        onShare: onShare,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeSegment extends StatelessWidget {
  const _HomeSegment({
    required this.label,
    required this.active,
    required this.onTap,
    this.width,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;
  final double? width;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: width,
        constraints: width == null ? const BoxConstraints(minWidth: 90) : null,
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 15),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: active ? const Color(0xFF2588F8) : const Color(0xFF424242),
              fontSize: 14,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeToolbarButton extends StatelessWidget {
  const _HomeToolbarButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.size = 21,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 24,
          height: 28,
          child: Icon(icon, size: size, color: const Color(0xFF202020)),
        ),
      ),
    );
  }
}

class _HomeDocumentRow extends ConsumerWidget {
  const _HomeDocumentRow({
    required this.item,
    required this.selected,
    required this.selecting,
    required this.onTap,
    required this.onFavorite,
    required this.onMenu,
  });

  final FileItem item;
  final bool selected;
  final bool selecting;
  final VoidCallback onTap;
  final VoidCallback onFavorite;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final showExtensions = ref.watch(showExtensionsProvider);
    return SizedBox(
      height: 66,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Row(
          children: [
            Container(
              width: 35,
              height: 52,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: const Color(0xFFE4E4E4)),
                borderRadius: BorderRadius.circular(5),
              ),
              child: _FileThumbnail(item: item, compactPage: true),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _displayName(item, showExtensions),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF171717),
                      fontSize: 15,
                      fontWeight: FontWeight.w400,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${item.sizeBytes} bytes',
                    style: const TextStyle(
                      color: Color(0xFFBDBDBD),
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            if (selecting)
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected
                    ? const Color(0xFF2588F8)
                    : const Color(0xFFBDBDBD),
              )
            else ...[
              _HomeDocumentAction(
                tooltip: l10n.favorite,
                icon: item.isFavorite
                    ? Icons.star_rounded
                    : Icons.star_border_rounded,
                color: item.isFavorite
                    ? const Color(0xFFFFB62D)
                    : const Color(0xFFBDBDBD),
                onTap: onFavorite,
              ),
              const SizedBox(width: 10),
              _HomeDocumentAction(
                tooltip: l10n.more,
                icon: Icons.more_horiz_rounded,
                color: const Color(0xFFBDBDBD),
                onTap: onMenu,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HomeDocumentAction extends StatelessWidget {
  const _HomeDocumentAction({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 24,
          height: 30,
          child: Icon(icon, size: 21, color: color),
        ),
      ),
    );
  }
}

class _HomeBulkActions extends StatelessWidget {
  const _HomeBulkActions({
    required this.count,
    required this.canOutput,
    required this.onDelete,
    required this.onPrint,
    required this.onShare,
  });

  final int count;
  final bool canOutput;
  final VoidCallback onDelete;
  final VoidCallback onPrint;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Text('${l10n.selected} $count'),
        TextButton.icon(
          onPressed: onDelete,
          icon: const Icon(Icons.delete_outline_rounded),
          label: Text(l10n.delete),
        ),
        TextButton.icon(
          onPressed: canOutput ? onPrint : null,
          icon: const Icon(Icons.print_outlined),
          label: Text(l10n.printTool),
        ),
        TextButton.icon(
          onPressed: canOutput ? onShare : null,
          icon: const Icon(Icons.ios_share_rounded),
          label: Text(l10n.shareTool),
        ),
      ],
    );
  }
}

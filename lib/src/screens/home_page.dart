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

  void _selectAll() {
    setState(() {
      if (_selected.length == _recent.length) {
        _selected.clear();
      } else {
        _selected
          ..clear()
          ..addAll(_recent.map((item) => item.id));
      }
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

  String _dateGroup(FileItem item, AppLocalizations l) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = item.lastOpenedAt ?? item.modifiedAt;
    if (!date.isBefore(today)) return l.today;
    if (!date.isBefore(today.subtract(const Duration(days: 7)))) {
      return l.lastWeek;
    }
    return l.olderFiles;
  }

  List<Widget> _groupedFiles(AppLocalizations l) {
    final groups = <String, List<FileItem>>{};
    for (final item in _recent) {
      groups.putIfAbsent(_dateGroup(item, l), () => []).add(item);
    }
    return [
      for (final group in groups.entries) ...[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          child: AppSectionHeader(title: group.key),
        ),
        for (final item in group.value)
          _FileListCard(
            item: item,
            selected: _selected.contains(item.id),
            selecting: _selecting,
            onTap: () => _selecting ? _toggleSelection(item.id) : _open(item),
            onFavorite: () => _toggleFavorite(item),
            onMenu: () => _showFileMenu(item),
          ),
      ],
    ];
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
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Text(
          l10n.workspaceTitle,
          style: Theme.of(
            context,
          ).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: AppSpacing.lg),
        TextField(
          decoration: InputDecoration(
            hintText: l10n.search,
            prefixIcon: const Icon(Icons.search),
          ),
          onChanged: (value) {
            _query = value;
            _loadRecent();
          },
        ),
        const SizedBox(height: AppSpacing.lg),
        _RecentToolsCard(
          onViewAll: () => context.go('/tools'),
          recent: _recentTools,
          onOpen: _openingTool ? null : _openTool,
        ),
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          spacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ChoiceChip(
              label: Text(l10n.recent),
              selected: !_favoritesOnly,
              onSelected: (_) {
                setState(() => _favoritesOnly = false);
                _loadRecent();
              },
            ),
            const SizedBox(width: AppSpacing.sm),
            ChoiceChip(
              label: Text(l10n.favorites),
              selected: _favoritesOnly,
              onSelected: (_) {
                setState(() => _favoritesOnly = true);
                _loadRecent();
              },
            ),
            IconButton(
              tooltip: l10n.filter,
              onPressed: _showFilter,
              icon: const Icon(Icons.tune_outlined),
            ),
            IconButton(
              tooltip: l10n.toggleView,
              onPressed: () => setState(() => _grid = !_grid),
              icon: Icon(
                _grid ? Icons.view_list_outlined : Icons.grid_view_outlined,
              ),
            ),
            IconButton(
              tooltip: l10n.select,
              onPressed: () => setState(() {
                _selecting = !_selecting;
                _selected.clear();
              }),
              icon: const Icon(Icons.check_circle_outline),
            ),
          ],
        ),
        if (_selecting)
          AppSurface(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('${l10n.selected} ${_selected.length}'),
                TextButton(onPressed: _selectAll, child: Text(l10n.selectAll)),
                TextButton(
                  onPressed: () => setState(() {
                    _selecting = false;
                    _selected.clear();
                  }),
                  child: Text(l10n.done),
                ),
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        if (_recent.isEmpty)
          AppEmptyState(
            icon: Icons.description_outlined,
            title: l10n.recentDocuments,
            message: l10n.noRecentDocuments,
          )
        else if (_grid)
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent:
                  200 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 2),
              mainAxisExtent:
                  110 + 80 * MediaQuery.textScalerOf(context).scale(1),
              crossAxisSpacing: AppSpacing.md,
              mainAxisSpacing: AppSpacing.md,
            ),
            itemCount: _recent.length,
            itemBuilder: (context, index) => _FileGridCard(
              item: _recent[index],
              selected: _selected.contains(_recent[index].id),
              selecting: _selecting,
              onTap: () => _selecting
                  ? _toggleSelection(_recent[index].id)
                  : _open(_recent[index]),
              onFavorite: () => _toggleFavorite(_recent[index]),
              onMenu: () => _showFileMenu(_recent[index]),
            ),
          )
        else
          ..._groupedFiles(l10n),
        if (_selecting && _selected.isNotEmpty)
          Card(
            child: OverflowBar(
              children: [
                Text('${l10n.selected} ${_selected.length}'),
                TextButton.icon(
                  onPressed: _bulkDelete,
                  icon: const Icon(Icons.delete_outline),
                  label: Text(l10n.delete),
                ),
                TextButton.icon(
                  onPressed: canOutput ? _bulkPrint : null,
                  icon: const Icon(Icons.print_outlined),
                  label: Text(l10n.printTool),
                ),
                TextButton.icon(
                  onPressed: canOutput ? _bulkShare : null,
                  icon: const Icon(Icons.ios_share_outlined),
                  label: Text(l10n.shareTool),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

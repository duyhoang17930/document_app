part of 'app_pages.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<FileItem> _recent = const [];
  String _query = '';
  bool _favoritesOnly = false;
  bool _grid = false;
  DocumentFileType? _type;
  bool _selecting = false;
  final Set<String> _selected = <String>{};

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    await LocalDocumentLibrary.instance.initialize();
    final recent = await LocalDocumentLibrary.instance.repository.list(
      query: _query,
      favoritesOnly: _favoritesOnly,
      type: _type,
    );
    if (mounted) setState(() => _recent = recent);
  }

  Future<void> _open(FileItem item) async {
    await LocalDocumentLibrary.instance.markOpened(item);
    if (mounted) context.push('/editor', extra: item);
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
    final l10n = AppLocalizations.of(context);
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.8,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                leading: const Icon(Icons.open_in_new),
                title: Text(l10n.open),
                onTap: () => Navigator.pop(context, 'open'),
              ),
              ListTile(
                leading: const Icon(Icons.drive_file_rename_outline),
                title: Text(l10n.rename),
                onTap: () => Navigator.pop(context, 'rename'),
              ),
              ListTile(
                leading: const Icon(Icons.copy_outlined),
                title: Text(l10n.duplicate),
                onTap: () => Navigator.pop(context, 'duplicate'),
              ),
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(l10n.fileInfo),
                onTap: () => Navigator.pop(context, 'info'),
              ),
              ListTile(
                leading: const Icon(Icons.ios_share_outlined),
                title: Text(l10n.shareTool),
                onTap: () => Navigator.pop(context, 'share'),
              ),
              ListTile(
                leading: const Icon(Icons.print_outlined),
                title: Text(l10n.printTool),
                onTap: () => Navigator.pop(context, 'print'),
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: Text(
                  l10n.delete,
                  style: const TextStyle(color: Colors.red),
                ),
                onTap: () => Navigator.pop(context, 'delete'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'open':
        await _open(item);
      case 'rename':
        await _rename(item);
      case 'duplicate':
        await _duplicate(item);
      case 'info':
        await _showInfo(item);
      case 'share':
        await _printOrShare(item, share: true);
      case 'print':
        await _printOrShare(item, share: false);
      case 'delete':
        await _confirmDelete(item);
    }
  }

  Future<void> _rename(FileItem item) async {
    final controller = TextEditingController(text: item.name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context).rename),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: Text(AppLocalizations.of(context).save),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || name == null || name.isEmpty || name == item.name) return;
    final location = item.location;
    if (location is SandboxLocation) {
      final oldFile = File(location.path);
      final newPath = '${oldFile.parent.path}${Platform.pathSeparator}$name';
      await oldFile.rename(newPath);
      await LocalDocumentLibrary.instance.repository.save(
        item.copyWith(
          name: name,
          location: SandboxLocation(newPath),
          sizeBytes: await File(newPath).length(),
        ),
      );
      await LocalDocumentLibrary.instance.persistMetadata();
      await _loadRecent();
    }
  }

  Future<void> _duplicate(FileItem item) async {
    final location = item.location;
    final service = LocalDocumentLibrary.instance.fileService;
    if (location is! SandboxLocation || service == null) return;
    final copy = await service.importBytes(
      bytes: await File(location.path).readAsBytes(),
      name: item.name,
    );
    await LocalDocumentLibrary.instance.repository.save(copy);
    await LocalDocumentLibrary.instance.persistMetadata();
    await _loadRecent();
  }

  Future<void> _confirmDelete(FileItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context).delete),
        content: Text(AppLocalizations.of(context).deleteConfirmation),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(AppLocalizations.of(context).delete),
          ),
        ],
      ),
    );
    if (confirmed == true) await _delete(item);
  }

  Future<void> _showInfo(FileItem item) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(item.name),
      content: Text(
        '${item.type.name.toUpperCase()}\n${item.sizeBytes} bytes\n${item.modifiedAt}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(AppLocalizations.of(context).close),
        ),
      ],
    ),
  );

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

  Future<void> _printOrShare(FileItem item, {required bool share}) async {
    final location = item.location;
    if (item.type != DocumentFileType.pdf || location is! SandboxLocation) {
      _showMessage('Printing and sharing require a PDF.');
      return;
    }
    final bytes = await File(location.path).readAsBytes();
    if (share) {
      await Printing.sharePdf(bytes: bytes, filename: item.name);
    } else {
      await Printing.layoutPdf(onLayout: (_) async => bytes);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
        _RecentToolsCard(onViewAll: () => context.go('/tools')),
        const SizedBox(height: AppSpacing.lg),
        Row(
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
            const Spacer(),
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
            child: Row(
              children: [
                Text('${l10n.selected} ${_selected.length}'),
                const Spacer(),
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
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 180,
              mainAxisExtent: 150,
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
          ..._recent.map(
            (item) => _FileListCard(
              item: item,
              selected: _selected.contains(item.id),
              selecting: _selecting,
              onTap: () => _selecting ? _toggleSelection(item.id) : _open(item),
              onFavorite: () => _toggleFavorite(item),
              onMenu: () => _showFileMenu(item),
            ),
          ),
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
                  onPressed: _bulkPrint,
                  icon: const Icon(Icons.print_outlined),
                  label: Text(l10n.printTool),
                ),
                TextButton.icon(
                  onPressed: _bulkShare,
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

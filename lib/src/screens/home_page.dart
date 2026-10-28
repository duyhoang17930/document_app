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
  bool _searching = false;
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  final _mainScrollController = ScrollController();
  final _searchScrollController = ScrollController();
  final _scrollRegistration = TabScrollRegistration(0);
  final Set<String> _selected = <String>{};
  final _library = LocalDocumentLibrary.instance;
  int _loadVersion = 0;
  bool _libraryRefreshQueued = false;

  @override
  void initState() {
    super.initState();
    _library.addListener(_onLibraryChanged);
    _loadRecent();
  }

  @override
  void dispose() {
    _library.removeListener(_onLibraryChanged);
    homeSelectionMode.value = false;
    _scrollRegistration.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _mainScrollController.dispose();
    _searchScrollController.dispose();
    super.dispose();
  }

  void _onLibraryChanged() {
    if (!mounted || _libraryRefreshQueued) return;
    _libraryRefreshQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _libraryRefreshQueued = false;
      if (mounted) unawaited(_loadRecent());
    });
  }

  Future<void> _loadRecent() async {
    final version = ++_loadVersion;
    await LocalDocumentLibrary.instance.initializeForDisplay();
    await _refreshRecent(version);
    unawaited(_refreshAfterMaintenance(version));
  }

  Future<void> _refreshAfterMaintenance(int version) async {
    await WidgetsBinding.instance.endOfFrame;
    await LocalDocumentLibrary.instance.startMaintenance();
    if (mounted && version == _loadVersion) await _refreshRecent(version);
  }

  Future<void> _refreshRecent(int version) async {
    final library = LocalDocumentLibrary.instance;
    final results = await Future.wait<Object>([
      library.repository.list(
        query: _query,
        favoritesOnly: _favoritesOnly,
        type: _type,
      ),
      library.recentTools(),
    ]);
    final recent = results[0] as List<FileItem>;
    final tools = results[1] as List<String>;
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
    String? pdfPassword;
    if (item.type == DocumentFileType.pdf) {
      final entered = await promptPdfPassword(
        context,
        item,
        const OfflineDocumentToolService(),
      );
      if (!mounted || entered == null) return;
      pdfPassword = entered.isEmpty ? null : entered;
    }
    await LocalDocumentLibrary.instance.markOpened(item);
    if (mounted) {
      await context.push(
        '/editor',
        extra: DocumentEditorArgs(item: item, pdfPassword: pdfPassword),
      );
    }
    await _loadRecent();
  }

  Future<void> _toggleFavorite(FileItem item, {bool refresh = true}) async {
    await LocalDocumentLibrary.instance.repository.save(
      item.copyWith(isFavorite: !item.isFavorite),
    );
    await LocalDocumentLibrary.instance.persistMetadata();
    if (refresh) await _loadRecent();
  }

  Future<void> _delete(FileItem item) async {
    final service = LocalDocumentLibrary.instance.fileService;
    if (service != null) await service.delete(item);
    DocumentThumbnailService.instance.invalidate(item);
    await LocalDocumentLibrary.instance.repository.delete(item.id);
    await LocalDocumentLibrary.instance.persistMetadata();
    await _loadRecent();
  }

  Future<void> _showFileMenu(FileItem item) async {
    await showLibraryFileActions(
      context,
      item,
      onFavorite: (item) => _toggleFavorite(item, refresh: false),
    );
    await _loadRecent();
  }

  void _startSearch() {
    if (_searching) return;
    setState(() => _searching = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocusNode.requestFocus();
    });
  }

  Future<void> _cancelSearch() async {
    _searchFocusNode.unfocus();
    _searchController.clear();
    setState(() {
      _searching = false;
      _query = '';
    });
    await _loadRecent();
  }

  Future<void> _updateSearch(String value) async {
    if (_query == value) return;
    setState(() => _query = value);
    await _loadRecent();
  }

  Future<void> _showFilter() async {
    final result = await showModalBottomSheet<_FilterResult>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      showDragHandle: false,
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

  void _enterSelection() {
    setState(() {
      _selecting = true;
      _selected.clear();
    });
    homeSelectionMode.value = true;
  }

  void _leaveSelection() {
    setState(() {
      _selecting = false;
      _selected.clear();
    });
    homeSelectionMode.value = false;
  }

  void _toggleSelectAll() {
    final ids = _recent.map((item) => item.id).toSet();
    setState(() {
      if (ids.isNotEmpty && ids.every(_selected.contains)) {
        _selected.removeAll(ids);
      } else {
        _selected.addAll(ids);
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
      _showMessage(AppLocalizations.of(context).singlePdfRequired);
      return;
    }
    final files = _library.fileService;
    if (files == null) return;
    final bytes = Uint8List.fromList(await files.read(item));
    if (!mounted) return;
    await WordPrintSheet.show(
      context,
      pdf: bytes,
      name: item.name,
      service: const WordPrintService(),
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
      _showMessage(AppLocalizations.of(context).singlePdfRequired);
      return;
    }
    final files = _library.fileService;
    if (files == null) return;
    await Printing.sharePdf(
      bytes: Uint8List.fromList(await files.read(item)),
      filename: item.name,
    );
  }

  void _showMessage(String message) {
    AppAnnouncementBar.show(context, message: message);
  }

  @override
  Widget build(BuildContext context) {
    _scrollRegistration.update(
      context,
      _searching ? _searchScrollController : _mainScrollController,
      enabled: !_selecting,
    );
    final l10n = AppLocalizations.of(context);
    final selectedItems = _recent
        .where((f) => _selected.contains(f.id))
        .toList();
    final canOutput =
        selectedItems.length == 1 &&
        selectedItems.single.type == DocumentFileType.pdf;
    // The body extends behind the floating glass nav. Keep the final content
    // scrollable above its 78px surface plus a small visual clearance.
    final bottomPadding = 96.0;
    return AnimatedSwitcher(
      duration: AppMotion.resolve(context, AppMotion.enter),
      reverseDuration: AppMotion.resolve(context, AppMotion.exit),
      switchInCurve: AppMotion.curve,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, .025),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: _searching
          ? KeyedSubtree(
              key: const ValueKey('home-search'),
              child: _HomeSearchView(
                scrollController: _searchScrollController,
                controller: _searchController,
                focusNode: _searchFocusNode,
                recent: _recent,
                favoritesOnly: _favoritesOnly,
                grid: _grid,
                onChanged: _updateSearch,
                onCancel: _cancelSearch,
                onFavoritesChanged: (value) {
                  setState(() => _favoritesOnly = value);
                  _loadRecent();
                },
                onToggleView: () => setState(() => _grid = !_grid),
                onOpen: _open,
                onFavorite: _toggleFavorite,
                onMenu: _showFileMenu,
                bottomPadding: bottomPadding,
              ),
            )
          : _selecting
          ? KeyedSubtree(
              key: const ValueKey('home-selection'),
              child: _HomeSelectionView(
                recent: _recent,
                selected: _selected,
                onDone: _leaveSelection,
                onSelectAll: _toggleSelectAll,
                onToggleSelection: _toggleSelection,
                onDelete: _bulkDelete,
                onPrint: _bulkPrint,
                onShare: _bulkShare,
              ),
            )
          : KeyedSubtree(
              key: const ValueKey('home-main'),
              child: RefreshIndicator(
                onRefresh: _loadRecent,
                child: ListView(
                  key: const PageStorageKey<String>('home-main-scroll'),
                  controller: _mainScrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.only(bottom: bottomPadding),
                  children: [
                    _HomeHeader(
                      title: l10n.workspaceTitle,
                      onSearchTap: _startSearch,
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
                      onToggleSelection: _enterSelection,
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
              ),
            ),
    );
  }
}

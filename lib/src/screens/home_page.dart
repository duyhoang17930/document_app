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
  int _loadVersion = 0;

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  @override
  void dispose() {
    homeSelectionMode.value = false;
    _scrollRegistration.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _mainScrollController.dispose();
    _searchScrollController.dispose();
    super.dispose();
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
    await printPdfBytes(
      await File((item.location as SandboxLocation).path).readAsBytes(),
      name: item.name,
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
    await Printing.sharePdf(
      bytes: await File((item.location as SandboxLocation).path).readAsBytes(),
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

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.title, required this.onSearchTap});

  final String title;
  final VoidCallback onSearchTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 197,
      child: Stack(
        children: [
          Positioned(
            top: 22,
            right: 8,
            child: _PageSettingsButton(
              label: AppLocalizations.of(context).settings,
              onPressed: () => context.push('/settings'),
            ),
          ),
          Positioned(
            left: 18,
            top: 71,
            child: Text(
              title,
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
            left: 14,
            right: 14,
            top: 133,
            child: _HomeSearch(onTap: onSearchTap),
          ),
        ],
      ),
    );
  }
}

class _HomeSearch extends StatelessWidget {
  const _HomeSearch({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppSearchField(
      hintText: AppLocalizations.of(context).search,
      readOnly: true,
      onTap: onTap,
      fontSize: 14,
    );
  }
}

class _HomeSearchView extends StatelessWidget {
  const _HomeSearchView({
    required this.scrollController,
    required this.controller,
    required this.focusNode,
    required this.recent,
    required this.favoritesOnly,
    required this.grid,
    required this.onChanged,
    required this.onCancel,
    required this.onFavoritesChanged,
    required this.onToggleView,
    required this.onOpen,
    required this.onFavorite,
    required this.onMenu,
    required this.bottomPadding,
  });

  final ScrollController scrollController;
  final TextEditingController controller;
  final FocusNode focusNode;
  final List<FileItem> recent;
  final bool favoritesOnly;
  final bool grid;
  final ValueChanged<String> onChanged;
  final VoidCallback onCancel;
  final ValueChanged<bool> onFavoritesChanged;
  final VoidCallback onToggleView;
  final ValueChanged<FileItem> onOpen;
  final ValueChanged<FileItem> onFavorite;
  final ValueChanged<FileItem> onMenu;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    final rowHeight = recent.isEmpty
        ? 196.0
        : (102 + (recent.length * 84)).toDouble();
    final gridRows = (recent.length + 2) ~/ 3;
    final gridHeight = recent.isEmpty
        ? 196.0
        : (102 + (gridRows * 184) + ((gridRows - 1) * 6)).toDouble();

    return ListView(
      key: const PageStorageKey<String>('home-search-scroll'),
      controller: scrollController,
      padding: EdgeInsets.only(bottom: bottomPadding),
      children: [
        SizedBox(
          height: 80,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: AppSearchField(
                    controller: controller,
                    focusNode: focusNode,
                    autofocus: true,
                    onChanged: onChanged,
                    textInputAction: TextInputAction.search,
                    hintText: l10n.search,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(width: 12),
                InkWell(
                  onTap: onCancel,
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Text(
                      l10n.cancel,
                      style: TextStyle(
                        fontFamily: AppTypography.textFamily,
                        fontFamilyFallback: AppTypography.fallbackFamilies,
                        fontSize: 16,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Container(
          height: grid ? gridHeight : rowHeight,
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.fromLTRB(14, 18, 14, 16),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 38,
                child: Row(
                  children: [
                    _HomeSearchTab(
                      label: l10n.recent,
                      active: !favoritesOnly,
                      onTap: () => onFavoritesChanged(false),
                    ),
                    const SizedBox(width: 26),
                    _HomeSearchTab(
                      label: l10n.favorites,
                      active: favoritesOnly,
                      onTap: () => onFavoritesChanged(true),
                    ),
                    const Spacer(),
                    _HomeToolbarButton(
                      tooltip: l10n.toggleView,
                      icon: grid
                          ? Icons.view_list_outlined
                          : Icons.grid_view_outlined,
                      size: 22,
                      selected: grid,
                      onTap: onToggleView,
                    ),
                  ],
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: Text(
                    l10n.recentDocuments,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontFamily: AppTypography.textFamily,
                      fontFamilyFallback: AppTypography.fallbackFamilies,
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (recent.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIconifyMaterial(
                        AppIcons.document(DocumentSemanticColor.unknown),
                        size: 26,
                        color: scheme.primary,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l10n.recentDocuments,
                        style: TextStyle(
                          fontFamily: AppTypography.textFamily,
                          fontFamilyFallback: AppTypography.fallbackFamilies,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.noRecentDocuments,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AppTypography.textFamily,
                          fontFamilyFallback: AppTypography.fallbackFamilies,
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                )
              else if (grid)
                Expanded(
                  child: GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisExtent: 184,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 6,
                        ),
                    itemCount: recent.length,
                    itemBuilder: (context, index) {
                      final item = recent[index];
                      return _FileGridCard(
                        item: item,
                        selected: false,
                        selecting: false,
                        onTap: () => onOpen(item),
                        onMenu: () => onMenu(item),
                      );
                    },
                  ),
                )
              else
                Expanded(
                  child: ListView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: recent.length,
                    itemExtent: 84,
                    itemBuilder: (context, index) {
                      final item = recent[index];
                      return _HomeDocumentRow(
                        item: item,
                        selected: false,
                        selecting: false,
                        onTap: () => onOpen(item),
                        onFavorite: () => onFavorite(item),
                        onMenu: () => onMenu(item),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HomeSearchTab extends StatelessWidget {
  const _HomeSearchTab({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppPressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: active ? scheme.primary : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.textFamily,
              fontFamilyFallback: AppTypography.fallbackFamilies,
              color: active ? scheme.onSurface : scheme.onSurfaceVariant,
              fontSize: 16,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeSelectionView extends StatelessWidget {
  const _HomeSelectionView({
    required this.recent,
    required this.selected,
    required this.onDone,
    required this.onSelectAll,
    required this.onToggleSelection,
    required this.onDelete,
    required this.onPrint,
    required this.onShare,
  });

  final List<FileItem> recent;
  final Set<String> selected;
  final VoidCallback onDone;
  final VoidCallback onSelectAll;
  final ValueChanged<String> onToggleSelection;
  final VoidCallback onDelete;
  final VoidCallback onPrint;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    final selectedPdfCount = recent
        .where((item) => selected.contains(item.id))
        .where((item) => item.type == DocumentFileType.pdf)
        .length;
    final canOutput = selected.length == 1 && selectedPdfCount == 1;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return ColoredBox(
      color: scheme.surface,
      child: Stack(
        children: [
          ListView.builder(
            padding: EdgeInsets.only(bottom: 82 + bottomInset),
            itemCount: recent.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return SizedBox(
                  height: 74,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 116,
                        child: _SelectionHeaderButton(
                          label: l10n.done,
                          onTap: onDone,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          '${l10n.select} (${selected.length})',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AppTypography.displayFamily,
                            fontFamilyFallback: AppTypography.fallbackFamilies,
                            color: scheme.onSurface,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 116,
                        child: _SelectionHeaderButton(
                          label: l10n.selectAll,
                          onTap: onSelectAll,
                        ),
                      ),
                    ],
                  ),
                );
              }
              final item = recent[index - 1];
              final isSelected = selected.contains(item.id);
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: SizedBox(
                  height: 84,
                  child: _HomeDocumentRow(
                    item: item,
                    selected: isSelected,
                    selecting: true,
                    selectionIndicator: _SelectionCircle(selected: isSelected),
                    onTap: () => onToggleSelection(item.id),
                    onFavorite: () {},
                    onMenu: () {},
                  ),
                ),
              );
            },
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _HomeSelectionActions(
              canDelete: selected.isNotEmpty,
              canOutput: canOutput,
              bottomInset: bottomInset,
              onDelete: onDelete,
              onPrint: onPrint,
              onShare: onShare,
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectionHeaderButton extends StatelessWidget {
  const _SelectionHeaderButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppPressable(
      onTap: onTap,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.textFamily,
              fontFamilyFallback: AppTypography.fallbackFamilies,
              color: scheme.primary,
              fontSize: 16,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectionCircle extends StatelessWidget {
  const _SelectionCircle({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 21,
      height: 21,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected ? scheme.primary : Colors.transparent,
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? scheme.primary : scheme.onSurfaceVariant,
          width: 1.5,
        ),
      ),
      child: selected
          ? const Icon(Icons.check, size: 14, color: Colors.white)
          : null,
    );
  }
}

class _HomeSelectionActions extends StatelessWidget {
  const _HomeSelectionActions({
    required this.canDelete,
    required this.canOutput,
    required this.bottomInset,
    required this.onDelete,
    required this.onPrint,
    required this.onShare,
  });

  final bool canDelete;
  final bool canOutput;
  final double bottomInset;
  final VoidCallback onDelete;
  final VoidCallback onPrint;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.fromLTRB(24, 10, 24, 8 + bottomInset),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: scheme.onSurface.withValues(alpha: .08),
            blurRadius: 12,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _SelectionAction(
            icon: Icons.delete_outline,
            label: AppLocalizations.of(context).delete,
            enabled: canDelete,
            activeColor: const Color(0xFFE5484D),
            onTap: onDelete,
          ),
          _SelectionAction(
            icon: Icons.print_outlined,
            label: AppLocalizations.of(context).printTool,
            enabled: canOutput,
            onTap: onPrint,
          ),
          _SelectionAction(
            icon: Icons.ios_share_outlined,
            label: AppLocalizations.of(context).shareTool,
            enabled: canOutput,
            onTap: onShare,
          ),
        ],
      ),
    );
  }
}

class _SelectionAction extends StatelessWidget {
  const _SelectionAction({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onTap,
    this.activeColor,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final VoidCallback onTap;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = enabled
        ? (activeColor ?? scheme.primary)
        : scheme.onSurfaceVariant.withValues(alpha: .34);
    return AppPressable(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 82,
        height: 58,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AppIconifyMaterial(icon, size: 21, color: color),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontFamily: AppTypography.textFamily,
                fontFamilyFallback: AppTypography.fallbackFamilies,
                color: color,
                fontSize: 12,
              ),
            ),
          ],
        ),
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
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    final appColors = OfficeAppColors.of(context);
    final tools = [
      for (final action in recent)
        ..._toolSpecs(l10n).where((tool) => tool.action == action),
    ].take(4).toList();
    return AppLowerPerimeterBorder(
      color: appColors.accentBorder,
      radius: 17,
      child: Container(
        height: 138,
        margin: const EdgeInsets.symmetric(horizontal: 14),
        padding: const EdgeInsets.fromLTRB(15, 15, 15, 0),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.all(Radius.circular(17)),
        ),
        child: Column(
          children: [
            SizedBox(
              height: 18,
              child: Row(
                children: [
                  AppIconifyMaterial(
                    Icons.grid_view_outlined,
                    assetPath: 'assets/icons/home/recent-tools.svg',
                    size: 26,
                    assetColor: scheme.primary,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      l10n.recentTools,
                      style: TextStyle(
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
                      width: 68,
                      height: 18,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                l10n.viewAll,
                                style: TextStyle(
                                  color: scheme.primary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w400,
                                  height: 16 / 14,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          AppIconifyMaterial(
                            Icons.chevron_right,
                            assetPath: 'assets/icons/home/view-all-chevron.svg',
                            size: 11,
                            assetColor: scheme.primary,
                            color: scheme.primary,
                          ),
                        ],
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
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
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
    final scheme = Theme.of(context).colorScheme;
    return AppPressable(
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
                color: const Color(0xFFF5F5F5),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: scheme.onSurface.withValues(alpha: 0.08),
                    blurRadius: 10,
                    spreadRadius: 1,
                  ),
                ],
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
                    style: TextStyle(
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

class _HomeToolGlyph extends StatelessWidget {
  const _HomeToolGlyph({required this.tool});

  final _ToolSpec tool;

  @override
  Widget build(BuildContext context) {
    return _WordOfficeToolIcon(tool: tool, size: 37);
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
    final scheme = Theme.of(context).colorScheme;
    final gridRows = (recent.length + 2) ~/ 3;
    final listEntries = _homeDocumentListEntries(recent);
    final listHeaderCount = listEntries
        .where((entry) => entry.group != null)
        .length;
    final double gridCardHeight = gridRows == 0
        ? 357.0
        : (58 + (gridRows * 184) + ((gridRows - 1) * 6) + 20).toDouble();
    // Leave enough room for every section label, row, and the list's padding.
    final listContentHeight =
        44 + (recent.length * 84) + (listHeaderCount * 38);
    final double listCardHeight = listContentHeight > 357
        ? listContentHeight.toDouble()
        : 357.0;
    final double documentCardHeight = grid
        ? (gridCardHeight > 357 ? gridCardHeight : 357.0)
        : listCardHeight;
    return SizedBox(
      height: 71 + documentCardHeight,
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
                color: scheme.primaryContainer,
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
            top: 20,
            right: 10,
            child: SizedBox(
              height: 36,
              child: Align(
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _HomeToolbarButton(
                      tooltip: l10n.filter,
                      icon: Icons.tune_rounded,
                      assetPath: 'assets/icons/home/filter-sort.svg',
                      size: 19,
                      onTap: onFilter,
                    ),
                    const SizedBox(width: 8),
                    _HomeToolbarButton(
                      tooltip: l10n.toggleView,
                      icon: grid
                          ? Icons.view_list_outlined
                          : Icons.grid_view_outlined,
                      size: 17,
                      selected: grid,
                      onTap: onToggleView,
                    ),
                    const SizedBox(width: 8),
                    _HomeToolbarButton(
                      tooltip: l10n.select,
                      icon: selecting
                          ? Icons.check_circle_rounded
                          : Icons.check_circle_outline_rounded,
                      size: 18,
                      selected: selecting,
                      onTap: onToggleSelection,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 71,
            height: documentCardHeight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Stack(
                children: [
                  if (grid)
                    Positioned(
                      left: 14,
                      top: 28,
                      child: Text(
                        l10n.recentDocuments,
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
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
                  if (recent.isNotEmpty)
                    Positioned.fill(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          14,
                          grid ? 58 : 24,
                          14,
                          20,
                        ),
                        child: AnimatedSwitcher(
                          duration: AppMotion.resolve(context, AppMotion.enter),
                          switchInCurve: AppMotion.curve,
                          child: grid
                              ? GridView.builder(
                                  key: const ValueKey('document-grid'),
                                  physics: const NeverScrollableScrollPhysics(),
                                  gridDelegate:
                                      const SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: 3,
                                        mainAxisExtent: 184,
                                        crossAxisSpacing: 10,
                                        mainAxisSpacing: 6,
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
                                      onMenu: () => onMenu(item),
                                    );
                                  },
                                )
                              : ListView.builder(
                                  key: const ValueKey('document-list'),
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: listEntries.length,
                                  itemBuilder: (context, index) {
                                    final entry = listEntries[index];
                                    final group = entry.group;
                                    if (group != null) {
                                      return _HomeDocumentDateHeader(
                                        label: switch (group) {
                                          _HomeDocumentDateGroup.today =>
                                            l10n.today,
                                          _HomeDocumentDateGroup.lastWeek =>
                                            l10n.lastWeek,
                                          _HomeDocumentDateGroup.earlier =>
                                            l10n.olderFiles,
                                        },
                                      );
                                    }
                                    final item = entry.item!;
                                    return _HomeDocumentRow(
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
    final scheme = Theme.of(context).colorScheme;
    return AppPressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: AppMotion.resolve(context, const Duration(milliseconds: 180)),
        width: width,
        constraints: width == null ? const BoxConstraints(minWidth: 90) : null,
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 15),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? scheme.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: active ? scheme.primary : scheme.onSurfaceVariant,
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
    this.assetPath,
    this.selected = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final String? assetPath;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final iconColor = selected ? scheme.primary : scheme.onSurfaceVariant;
    return Tooltip(
      message: tooltip,
      child: AppPressable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        splashColor: scheme.primary.withValues(alpha: .18),
        highlightColor: scheme.primary.withValues(alpha: .12),
        child: AnimatedContainer(
          duration: AppMotion.resolve(
            context,
            const Duration(milliseconds: 160),
          ),
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? scheme.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: AppIconifyMaterial(
            icon,
            assetPath: assetPath,
            assetColor: assetPath == null ? null : iconColor,
            size: size,
            color: iconColor,
          ),
        ),
      ),
    );
  }
}

enum _HomeDocumentDateGroup { today, lastWeek, earlier }

class _HomeDocumentListEntry {
  const _HomeDocumentListEntry.header(this.group) : item = null;
  const _HomeDocumentListEntry.file(this.item) : group = null;

  final _HomeDocumentDateGroup? group;
  final FileItem? item;
}

List<_HomeDocumentListEntry> _homeDocumentListEntries(List<FileItem> files) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final entries = <_HomeDocumentListEntry>[];
  _HomeDocumentDateGroup? previousGroup;

  for (final item in files) {
    final modifiedAt = (item.lastOpenedAt ?? item.modifiedAt).toLocal();
    final modifiedDay = DateTime(
      modifiedAt.year,
      modifiedAt.month,
      modifiedAt.day,
    );
    final ageInDays = today.difference(modifiedDay).inDays;
    final group = ageInDays <= 0
        ? _HomeDocumentDateGroup.today
        : ageInDays < 7
        ? _HomeDocumentDateGroup.lastWeek
        : _HomeDocumentDateGroup.earlier;

    if (group != previousGroup) {
      entries.add(_HomeDocumentListEntry.header(group));
      previousGroup = group;
    }
    entries.add(_HomeDocumentListEntry.file(item));
  }
  return entries;
}

class _HomeDocumentDateHeader extends StatelessWidget {
  const _HomeDocumentDateHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 38,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          label,
          style: TextStyle(
            color: scheme.onSurfaceVariant.withValues(alpha: .64),
            fontSize: 13,
            fontWeight: FontWeight.w400,
          ),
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
    this.selectionIndicator,
  });

  final FileItem item;
  final bool selected;
  final bool selecting;
  final VoidCallback onTap;
  final VoidCallback onFavorite;
  final VoidCallback onMenu;
  final Widget? selectionIndicator;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final showExtensions = ref.watch(showExtensionsProvider);
    return SizedBox(
      height: 84,
      child: AppPressable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 46,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLowest,
                border: Border.all(color: scheme.outlineVariant),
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
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 16,
                      fontWeight: FontWeight.w400,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          _homeFileAge(
                            item.lastOpenedAt ?? item.modifiedAt,
                            Localizations.localeOf(context).languageCode ==
                                'vi',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 13,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Text(
                        _homeFileSize(item.sizeBytes),
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 13,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (selecting)
              selectionIndicator ??
                  AppIconifyMaterial(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    assetPath: 'assets/icons/home/select-items.svg',
                    assetColor: selected
                        ? scheme.primary
                        : scheme.onSurfaceVariant,
                    size: 19,
                    color: selected ? scheme.primary : scheme.onSurfaceVariant,
                  )
            else ...[
              _HomeDocumentAction(
                tooltip: l10n.favorite,
                icon: item.isFavorite
                    ? Icons.star_rounded
                    : Icons.star_border_rounded,
                assetPath: item.isFavorite
                    ? 'assets/icons/home/favorite-star-filled.svg'
                    : 'assets/icons/home/favorite-star.svg',
                assetColor: item.isFavorite
                    ? const Color(0xFFFFB62D)
                    : scheme.onSurfaceVariant,
                color: item.isFavorite
                    ? const Color(0xFFFFB62D)
                    : scheme.onSurfaceVariant,
                onTap: onFavorite,
              ),
              const SizedBox(width: 6),
              _HomeDocumentAction(
                tooltip: l10n.more,
                icon: Icons.more_horiz_rounded,
                assetPath: 'assets/icons/home/more-options.svg',
                assetColor: scheme.onSurfaceVariant,
                color: scheme.onSurfaceVariant,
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
    this.assetPath,
    this.assetColor,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final String? assetPath;
  final Color? assetColor;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: AppPressable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 40,
          height: 44,
          child: Center(
            child: AnimatedSwitcher(
              duration: AppMotion.resolve(context, AppMotion.press),
              transitionBuilder: (child, animation) => ScaleTransition(
                scale: animation,
                child: FadeTransition(opacity: animation, child: child),
              ),
              child: AppIconifyMaterial(
                key: ValueKey(icon.codePoint),
                icon,
                assetPath: assetPath,
                assetColor: assetColor,
                size: 18,
                color: color,
              ),
            ),
          ),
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
          icon: const AppIconifyMaterial(Icons.delete_outline_rounded),
          label: Text(l10n.delete),
        ),
        TextButton.icon(
          onPressed: canOutput ? onPrint : null,
          icon: const AppIconifyMaterial(Icons.print_outlined),
          label: Text(l10n.printTool),
        ),
        TextButton.icon(
          onPressed: canOutput ? onShare : null,
          icon: const AppIconifyMaterial(Icons.ios_share_rounded),
          label: Text(l10n.shareTool),
        ),
      ],
    );
  }
}

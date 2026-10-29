part of 'app_pages.dart';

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
                    key: const PageStorageKey<String>(
                      'home-search-document-grid',
                    ),
                    primary: false,
                    padding: EdgeInsets.zero,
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
                    key: const PageStorageKey<String>(
                      'home-search-document-list',
                    ),
                    primary: false,
                    padding: EdgeInsets.zero,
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

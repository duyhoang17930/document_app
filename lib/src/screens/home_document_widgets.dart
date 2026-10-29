part of 'app_pages.dart';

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
                    width: 87,
                    active: !favoritesOnly,
                    onTap: () => onFavoritesChanged(false),
                  ),
                  _HomeSegment(
                    label: l10n.favorites,
                    width: 87,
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
                                  key: const PageStorageKey<String>(
                                    'home-main-document-grid',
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
                                  key: const PageStorageKey<String>(
                                    'home-main-document-list',
                                  ),
                                  primary: false,
                                  padding: EdgeInsets.zero,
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
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? scheme.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: active ? scheme.primary : scheme.onSurfaceVariant,
            fontSize: 14,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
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
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 84),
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
              child: Center(
                child: _FileThumbnail(item: item, compactPage: true),
              ),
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
                  Wrap(
                    spacing: 14,
                    runSpacing: 2,
                    children: [
                      Text(
                        _homeFileAge(
                          item.lastOpenedAt ?? item.modifiedAt,
                          Localizations.localeOf(context).languageCode == 'vi',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 13,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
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

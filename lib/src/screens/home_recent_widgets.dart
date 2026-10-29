part of 'app_pages.dart';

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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: AppLowerPerimeterBorder(
        color: appColors.accentBorder,
        radius: 17,
        child: Container(
          height: 150,
          padding: const EdgeInsets.fromLTRB(15, 4, 15, 12),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.all(Radius.circular(17)),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 48,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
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
                      key: const ValueKey('home-recent-view-all'),
                      onTap: onViewAll,
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 68,
                        height: 48,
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
                              assetPath:
                                  'assets/icons/home/view-all-chevron.svg',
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
              const SizedBox(height: 4),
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
                  height: 82,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      const itemWidth = 78.0;
                      const itemSpacing = 4.0;
                      final columns =
                          ((constraints.maxWidth + itemSpacing) /
                                  (itemWidth + itemSpacing))
                              .floor()
                              .clamp(1, tools.length);
                      final visibleTools = tools.take(columns);
                      return Row(
                        mainAxisAlignment: visibleTools.length == 4
                            ? MainAxisAlignment.spaceBetween
                            : MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final tool in visibleTools) ...[
                            SizedBox(
                              width: itemWidth,
                              child: _HomeToolShortcut(
                                tool: tool,
                                onTap: onOpen == null
                                    ? null
                                    : () => onOpen!(tool),
                              ),
                            ),
                            if (tool != visibleTools.last)
                              const SizedBox(width: itemSpacing),
                          ],
                        ],
                      );
                    },
                  ),
                ),
            ],
          ),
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

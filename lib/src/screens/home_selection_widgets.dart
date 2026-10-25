part of 'app_pages.dart';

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

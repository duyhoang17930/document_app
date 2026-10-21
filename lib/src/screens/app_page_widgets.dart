part of 'app_pages.dart';

class _FilterResult {
  const _FilterResult(this.value);

  final DocumentFileType? value;
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.selected});

  final DocumentFileType? selected;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late DocumentFileType? _selected = widget.selected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final types = <(DocumentFileType, String)>[
      (DocumentFileType.docx, l10n.doc),
      (DocumentFileType.xlsx, l10n.sheet),
      (DocumentFileType.pptx, l10n.slide),
      (DocumentFileType.pdf, l10n.pdfTool),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.filter, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final type in types)
                ChoiceChip(
                  label: Text(type.$2),
                  selected: _selected == type.$1,
                  onSelected: (_) => setState(() => _selected = type.$1),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              OutlinedButton(
                onPressed: () => setState(() => _selected = null),
                child: Text(l10n.reset),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () =>
                    Navigator.pop(context, _FilterResult(_selected)),
                child: Text(l10n.ok),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StorageProvidersCard extends StatelessWidget {
  const _StorageProvidersCard({required this.onImport});

  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppSurface(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.cloud_outlined),
            title: Text(l10n.deviceFiles),
            subtitle: Text('${l10n.localCopyNotice}\n${l10n.deviceFilesHelp}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: onImport,
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.add_to_drive_outlined),
            title: const Text('Google Drive'),
            subtitle: const Text('Browse, import and upload files'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    const CloudFilesPage(provider: CloudProvider.googleDrive),
              ),
            ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.cloud_queue_outlined),
            title: const Text('Dropbox'),
            subtitle: const Text('Browse, import and upload files'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    const CloudFilesPage(provider: CloudProvider.dropbox),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilesListItem extends ConsumerWidget {
  const _FilesListItem({
    required this.item,
    required this.onTap,
    required this.onFavorite,
    required this.onMenu,
  });

  final FileItem item;
  final VoidCallback onTap;
  final VoidCallback onFavorite;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showExtensions = ref.watch(showExtensionsProvider);
    return Card(
      child: ListTile(
        leading: _FileThumbnail(item: item),
        title: Text(
          _displayName(item, showExtensions),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text('${item.sizeBytes} bytes'),
        onTap: onTap,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: AppLocalizations.of(context).favorite,
              onPressed: onFavorite,
              icon: Icon(item.isFavorite ? Icons.star : Icons.star_border),
            ),
            IconButton(
              tooltip: AppLocalizations.of(context).more,
              onPressed: onMenu,
              icon: const Icon(Icons.more_horiz),
            ),
          ],
        ),
      ),
    );
  }
}

class _FileGridCard extends ConsumerWidget {
  const _FileGridCard({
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
    final showExtensions = ref.watch(showExtensionsProvider);
    return Card(
      child: InkWell(
        borderRadius: AppRadius.card,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Column(
            children: [
              Expanded(child: _FileThumbnail(item: item, large: true)),
              Text(
                _displayName(item, showExtensions),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (selecting)
                    Icon(
                      selected
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      size: 18,
                    ),
                  if (!selecting) ...[
                    IconButton(
                      tooltip: AppLocalizations.of(context).favorite,
                      onPressed: onFavorite,
                      icon: Icon(
                        item.isFavorite ? Icons.star : Icons.star_border,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    IconButton(
                      tooltip: AppLocalizations.of(context).more,
                      onPressed: onMenu,
                      icon: const Icon(Icons.more_horiz),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileThumbnail extends ConsumerWidget {
  const _FileThumbnail({
    required this.item,
    this.large = false,
    this.compactPage = false,
  });

  final FileItem item;
  final bool large;
  final bool compactPage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = large ? 72.0 : 48.0;
    final child = SizedBox(
      width: compactPage ? 35 : size,
      height: compactPage ? 52 : size,
      child: _buildThumbnail(context, ref),
    );
    return child;
  }

  Widget _buildThumbnail(BuildContext context, WidgetRef ref) {
    final fallback = compactPage
        ? _DocumentPageFallback(item.type)
        : _DocumentTypeIcon(item.type, size: large ? 42 : 30);
    final fit = compactPage ? BoxFit.cover : BoxFit.contain;
    if (!ref.watch(showThumbnailsProvider)) {
      return fallback;
    }
    final location = item.location;
    if (item.type == DocumentFileType.image && location is SandboxLocation) {
      return ClipRRect(
        borderRadius: AppRadius.button,
        child: Image.file(
          File(location.path),
          width: double.infinity,
          height: double.infinity,
          fit: fit,
          errorBuilder: (context, error, stackTrace) => fallback,
        ),
      );
    }
    if (location is SandboxLocation &&
        {
          DocumentFileType.pdf,
          DocumentFileType.docx,
          DocumentFileType.xlsx,
          DocumentFileType.pptx,
        }.contains(item.type)) {
      return FutureBuilder<Uint8List?>(
        future: DocumentThumbnailService.instance.load(item),
        builder: (context, snapshot) => snapshot.data == null
            ? fallback
            : Image.memory(
                snapshot.data!,
                fit: fit,
                errorBuilder: (context, error, stackTrace) => fallback,
              ),
      );
    }
    return Center(child: fallback);
  }
}

class _DocumentPageFallback extends StatelessWidget {
  const _DocumentPageFallback(this.type);

  final DocumentFileType type;

  @override
  Widget build(BuildContext context) {
    final semantic = switch (type) {
      DocumentFileType.docx => DocumentSemanticColor.word,
      DocumentFileType.xlsx => DocumentSemanticColor.sheet,
      DocumentFileType.pptx => DocumentSemanticColor.slide,
      DocumentFileType.pdf => DocumentSemanticColor.pdf,
      DocumentFileType.image => DocumentSemanticColor.image,
      DocumentFileType.unknown => DocumentSemanticColor.unknown,
    };
    final color = semantic.resolve(Theme.of(context).colorScheme);
    return ColoredBox(
      color: Colors.white,
      child: Stack(
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: Container(height: 7, color: color),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(5, 14, 5, 5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(AppIcons.document(semantic), size: 16, color: color),
                const Spacer(),
                for (final width in [1.0, .78, .92])
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: width,
                      child: Container(
                        height: 2,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: .28),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _displayName(FileItem item, bool showExtensions) {
  if (showExtensions) return item.name;
  final dot = item.name.lastIndexOf('.');
  return dot > 0 ? item.name.substring(0, dot) : item.name;
}

class _ToolSpec {
  const _ToolSpec(this.icon, this.label, this.action, this.color, this.group);

  final IconData icon;
  final String label;
  final String action;
  final DocumentSemanticColor color;
  final String group;
}

class _TemplateKindChip extends StatelessWidget {
  const _TemplateKindChip({
    required this.label,
    required this.kind,
    required this.selected,
    required this.onTap,
    required this.color,
  });

  final String label;
  final String kind;
  final bool selected;
  final VoidCallback onTap;
  final DocumentSemanticColor color;

  @override
  Widget build(BuildContext context) {
    final resolved = color.resolve(Theme.of(context).colorScheme);
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.sm),
      child: ChoiceChip(
        label: Text(label),
        avatar: CircleAvatar(
          radius: 10,
          backgroundColor: resolved,
          child: Text(
            kind.substring(0, 1).toUpperCase(),
            style: const TextStyle(color: Colors.white, fontSize: 11),
          ),
        ),
        selected: selected,
        onSelected: (_) => onTap(),
      ),
    );
  }
}

class _TemplateCard extends StatelessWidget {
  const _TemplateCard({required this.template, required this.onTap});

  final LocalTemplateDefinition template;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 168 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 2),
      child: InkWell(
        borderRadius: AppRadius.card,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height:
                  165 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 2),
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: _TemplatePreviewPaper(template: template),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  template.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _TemplateTypeBadge(type: template.type, compact: true),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TemplatePreviewPaper extends StatelessWidget {
  const _TemplatePreviewPaper({required this.template});

  final LocalTemplateDefinition template;

  @override
  Widget build(BuildContext context) {
    final color = _templateColor(
      template.type,
    ).resolve(Theme.of(context).colorScheme);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: .07),
        border: Border.all(color: color.withValues(alpha: .25)),
        borderRadius: AppRadius.card,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              alignment: Alignment.centerLeft,
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ColoredIcon(
                    icon: _templateIcon(template.type),
                    color: color,
                    iconSize: 22,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    template.extension.toUpperCase(),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final line in template.previewLines.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: line == template.previewLines.first ? 12 : 10,
                    fontWeight: line == template.previewLines.first
                        ? FontWeight.w700
                        : null,
                    color: color.withValues(
                      alpha: line == template.previewLines.first ? .95 : .68,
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

class _TemplateTypeBadge extends StatelessWidget {
  const _TemplateTypeBadge({required this.type, this.compact = false});

  final DocumentFileType type;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = _templateColor(type).resolve(Theme.of(context).colorScheme);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5 : 8,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        type.extension.toUpperCase(),
        style: TextStyle(
          color: color,
          fontSize: compact ? 9 : 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

DocumentSemanticColor _templateColor(DocumentFileType type) => switch (type) {
  DocumentFileType.docx => DocumentSemanticColor.word,
  DocumentFileType.xlsx => DocumentSemanticColor.sheet,
  DocumentFileType.pptx => DocumentSemanticColor.slide,
  _ => DocumentSemanticColor.pdf,
};

IconData _templateIcon(DocumentFileType type) => switch (type) {
  DocumentFileType.docx => Icons.description_outlined,
  DocumentFileType.xlsx => Icons.table_chart_outlined,
  DocumentFileType.pptx => Icons.slideshow_outlined,
  _ => Icons.insert_drive_file_outlined,
};

class _ColoredIcon extends StatelessWidget {
  const _ColoredIcon({required this.icon, required this.color, this.iconSize});

  final IconData icon;
  final Color color;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    return ToolIconBadge(icon: icon, color: color, size: iconSize ?? 24);
  }
}

class _DocumentTypeIcon extends StatelessWidget {
  const _DocumentTypeIcon(this.type, {this.size = 30});

  final DocumentFileType type;
  final double size;

  @override
  Widget build(BuildContext context) {
    final semantic = switch (type) {
      DocumentFileType.docx => DocumentSemanticColor.word,
      DocumentFileType.xlsx => DocumentSemanticColor.sheet,
      DocumentFileType.pptx => DocumentSemanticColor.slide,
      DocumentFileType.pdf => DocumentSemanticColor.pdf,
      DocumentFileType.image => DocumentSemanticColor.image,
      DocumentFileType.unknown => DocumentSemanticColor.unknown,
    };
    return DocumentTypeBadge(type: semantic, size: size);
  }
}

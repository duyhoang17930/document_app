part of 'app_pages.dart';

class TemplatesPage extends StatefulWidget {
  const TemplatesPage({this.category, this.kind = 'pptx', super.key});

  final String? category;
  final String kind;

  @override
  State<TemplatesPage> createState() => _TemplatesPageState();
}

class _TemplatesPageState extends State<TemplatesPage> {
  bool _busy = false;
  late String _kind = widget.kind;
  String _query = '';
  String? _categoryView;
  List<String> _recentIds = const [];
  TextEditingController? _searchController;

  TextEditingController get _search =>
      _searchController ??= TextEditingController();

  @override
  void initState() {
    super.initState();
    _categoryView = widget.category;
    _search;
    _loadRecentTemplates();
  }

  @override
  void dispose() {
    _searchController?.dispose();
    super.dispose();
  }

  Future<void> _loadRecentTemplates() async {
    final recent = await LocalDocumentLibrary.instance.recentTemplateIds();
    if (mounted) setState(() => _recentIds = recent);
  }

  Future<void> _preview(LocalTemplateDefinition template) async {
    final create = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            _TemplateTypeBadge(type: template.type),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text(template.title)),
          ],
        ),
        scrollable: true,
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _TemplatePreviewPaper(template: template),
              const SizedBox(height: AppSpacing.md),
              Text(template.description),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '${template.category}  •  ${template.extension.toUpperCase()}  •  Offline',
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context).close),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const AppIconifyMaterial(Icons.add),
            label: Text(AppLocalizations.of(context).create),
          ),
        ],
      ),
    );
    if (create == true && mounted) await _create(template);
  }

  Future<String?> _nameDocument(String initial, String extension) async {
    final l = AppLocalizations.of(context);
    final name = await TextInputDialog.show(
      context,
      title: l.nameLabel,
      initialText: initial,
      confirmLabel: l.create,
      cancelLabel: l.cancel,
      validator: (value) => value.trim().isEmpty ? l.uiNameRequired : null,
    );
    if (name == null) return null;
    return name.toLowerCase().endsWith('.$extension')
        ? name
        : '$name.$extension';
  }

  Future<void> _create(LocalTemplateDefinition template) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final name = await _nameDocument(template.fileName, template.extension);
      if (name == null || !mounted) return;
      final library = LocalDocumentLibrary.instance;
      final service = await library.initialize();
      if (service == null) throw StateError('Local storage is unavailable.');
      final item = await service.importBytes(
        bytes:
            await LocalDocumentTemplateLibrary.assetBytes(template.id) ??
            LocalDocumentTemplateLibrary.bytes(template.id),
        name: name,
      );
      await library.repository.save(item);
      await library.recordTemplateUse(template.id);
      await library.markOpened(item);
      if (mounted) {
        setState(() {
          _recentIds = [
            template.id,
            ..._recentIds.where((id) => id != template.id),
          ].take(8).toList();
        });
      }
      if (mounted) await context.push('/editor', extra: item);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not create template: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createBlank() async {
    if (_busy) return;
    setState(() => _busy = true);
    final l = AppLocalizations.of(context);
    try {
      final name = await _nameDocument(l.blankDocument, _kind);
      if (name == null || !mounted) return;
      final library = LocalDocumentLibrary.instance;
      final service = await library.initialize();
      if (service == null) throw const PermissionFailure();
      final bytes = switch (_kind) {
        'xlsx' => LocalDocumentFactory.xlsx(),
        'pptx' => LocalDocumentFactory.pptx(text: ''),
        _ => LocalDocumentFactory.docx(text: ''),
      };
      final item = await service.importBytes(bytes: bytes, name: name);
      await library.repository.save(item);
      if (mounted) await context.push('/editor', extra: item);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.actionFailed)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _setKind(String kind) {
    setState(() {
      _kind = kind;
      _categoryView = null;
      _query = '';
      _search.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final templates = LocalDocumentTemplateLibrary.definitions
        .where(
          (template) =>
              template.type.extension == _kind &&
              (_query.isEmpty ||
                  '${template.title} ${template.description} ${template.category}'
                      .toLowerCase()
                      .contains(_query.toLowerCase())),
        )
        .toList();
    final categories = templates.map((template) => template.category).toSet();
    final recentTemplates = [
      for (final id in _recentIds)
        if (templates.any((template) => template.id == id))
          LocalDocumentTemplateLibrary.definition(id),
    ];

    return DecoratedBox(
      decoration: BoxDecoration(gradient: AppGradients.background(context)),
      child: ListView(
        padding: EdgeInsets.only(
          bottom: 112 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          if (_categoryView == null)
            _TemplateHeader(
              title: l10n.templates,
              controller: _search,
              onChanged: (value) => setState(() => _query = value),
            )
          else
            _TemplateCategoryHeader(
              title: _categoryView!,
              controller: _search,
              onBack: () => setState(() => _categoryView = null),
              onChanged: (value) => setState(() => _query = value),
            ),
          Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: _categoryView == null
                  ? const BorderRadius.vertical(top: Radius.circular(28))
                  : BorderRadius.zero,
            ),
            padding: _categoryView == null
                ? const EdgeInsets.fromLTRB(16, 16, 16, 24)
                : const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: _categoryView == null
                ? _TemplateCatalog(
                    kind: _kind,
                    categories: categories,
                    recentTemplates: recentTemplates,
                    filtered: templates,
                    busy: _busy,
                    onKindChanged: _setKind,
                    onCreateBlank: _createBlank,
                    onPreview: _preview,
                    onViewAll: (category) => context.push(
                      '/templates/category/${Uri.encodeComponent(category)}?kind=$_kind',
                    ),
                  )
                : _TemplateCategoryView(
                    templates: templates
                        .where((template) => template.category == _categoryView)
                        .toList(),
                    onPreview: _preview,
                  ),
          ),
        ],
      ),
    );
  }
}

class _TemplateCategoryHeader extends StatelessWidget {
  const _TemplateCategoryHeader({
    required this.title,
    required this.controller,
    required this.onBack,
    required this.onChanged,
  });

  final String title;
  final TextEditingController controller;
  final VoidCallback onBack;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 145,
      child: Column(
        children: [
          SizedBox(
            height: 55,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    onPressed: onBack,
                    padding: EdgeInsets.zero,
                    icon: const AppIconifyMaterial(Icons.arrow_back),
                    color: scheme.onSurface,
                    iconSize: 23,
                  ),
                ),
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: AppTypography.displayFamily,
                    fontFamilyFallback: AppTypography.fallbackFamilies,
                    color: scheme.onSurface,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  AppIconifyMaterial(
                    AppIcons.search,
                    assetPath: 'assets/icons/home/search.svg',
                    size: 18,
                    assetColor: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: controller,
                      onChanged: onChanged,
                      style: TextStyle(
                        fontFamily: AppTypography.textFamily,
                        fontFamilyFallback: AppTypography.fallbackFamilies,
                        fontSize: 15,
                        color: scheme.onSurface,
                      ),
                      decoration: InputDecoration(
                        hintText: AppLocalizations.of(context).search,
                        hintStyle: TextStyle(color: scheme.onSurfaceVariant),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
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

class _TemplateHeader extends StatelessWidget {
  const _TemplateHeader({
    required this.title,
    required this.controller,
    required this.onChanged,
  });

  final String title;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 197,
      child: Stack(
        children: [
          Positioned(
            top: 35,
            right: 20,
            child: InkWell(
              onTap: () => context.go('/settings'),
              borderRadius: BorderRadius.circular(10),
              child: AppIconifyMaterial(
                AppIcons.settings,
                assetPath: 'assets/icons/home/settings-gear.svg',
                size: 17,
                assetColor: scheme.onSurface,
              ),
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
            child: Container(
              height: 46,
              padding: const EdgeInsets.only(left: 10, right: 14),
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border.all(color: scheme.outlineVariant),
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
                  AppIconifyMaterial(
                    AppIcons.search,
                    assetPath: 'assets/icons/home/search.svg',
                    size: 16,
                    assetColor: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: controller,
                      onChanged: onChanged,
                      style: TextStyle(
                        fontFamily: AppTypography.textFamily,
                        fontFamilyFallback: AppTypography.fallbackFamilies,
                        fontSize: 14,
                        color: scheme.onSurface,
                      ),
                      decoration: InputDecoration(
                        hintText: AppLocalizations.of(context).search,
                        hintStyle: TextStyle(color: scheme.onSurfaceVariant),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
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

class _TemplateCatalog extends StatelessWidget {
  const _TemplateCatalog({
    required this.kind,
    required this.categories,
    required this.recentTemplates,
    required this.filtered,
    required this.busy,
    required this.onKindChanged,
    required this.onCreateBlank,
    required this.onPreview,
    required this.onViewAll,
  });

  final String kind;
  final Set<String> categories;
  final List<LocalTemplateDefinition> recentTemplates;
  final List<LocalTemplateDefinition> filtered;
  final bool busy;
  final ValueChanged<String> onKindChanged;
  final VoidCallback onCreateBlank;
  final ValueChanged<LocalTemplateDefinition> onPreview;
  final ValueChanged<String> onViewAll;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _TemplateKindChip(
                label: 'Docs',
                kind: 'docx',
                selected: kind == 'docx',
                onTap: () => onKindChanged('docx'),
                color: DocumentSemanticColor.word,
              ),
              _TemplateKindChip(
                label: 'Sheets',
                kind: 'xlsx',
                selected: kind == 'xlsx',
                onTap: () => onKindChanged('xlsx'),
                color: DocumentSemanticColor.sheet,
              ),
              _TemplateKindChip(
                label: 'Slides',
                kind: 'pptx',
                selected: kind == 'pptx',
                onTap: () => onKindChanged('pptx'),
                color: DocumentSemanticColor.slide,
              ),
            ],
          ),
        ),
        if (recentTemplates.isNotEmpty) ...[
          const SizedBox(height: 28),
          _TemplateSection(
            title: l10n.recent,
            templates: recentTemplates,
            onPreview: onPreview,
          ),
        ],
        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 48),
            child: AppEmptyState(
              icon: Icons.dashboard_outlined,
              title: l10n.templates,
              message: l10n.noFiles,
            ),
          ),
        for (final category in categories) ...[
          const SizedBox(height: 28),
          _TemplateSection(
            title: category,
            templates: filtered
                .where((template) => template.category == category)
                .toList(),
            onPreview: onPreview,
            onViewAll: () => onViewAll(category),
          ),
        ],
        const SizedBox(height: 18),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: busy ? null : onCreateBlank,
            icon: const AppIconifyMaterial(Icons.add),
            label: Text(l10n.blankDocument),
          ),
        ),
      ],
    );
  }
}

class _TemplateCategoryView extends StatelessWidget {
  const _TemplateCategoryView({
    required this.templates,
    required this.onPreview,
  });

  final List<LocalTemplateDefinition> templates;
  final ValueChanged<LocalTemplateDefinition> onPreview;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 12,
            mainAxisSpacing: 20,
            childAspectRatio: .56,
          ),
          itemCount: templates.length,
          itemBuilder: (context, index) => _TemplateCard(
            template: templates[index],
            onTap: () => onPreview(templates[index]),
            showFileName: true,
          ),
        ),
      ],
    );
  }
}

class _TemplateSection extends StatelessWidget {
  const _TemplateSection({
    required this.title,
    required this.templates,
    required this.onPreview,
    this.onViewAll,
  });

  final String title;
  final List<LocalTemplateDefinition> templates;
  final ValueChanged<LocalTemplateDefinition> onPreview;
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) {
    final moreLabel = Localizations.localeOf(context).languageCode == 'vi'
        ? 'Thêm'
        : AppLocalizations.of(context).viewAll;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontFamily: AppTypography.textFamily,
                  fontFamilyFallback: AppTypography.fallbackFamilies,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (onViewAll != null)
              InkWell(
                onTap: onViewAll,
                borderRadius: BorderRadius.circular(10),
                child: Row(
                  children: [
                    Text(
                      moreLabel,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                        fontSize: 15,
                      ),
                    ),
                    AppIconifyMaterial(
                      Icons.chevron_right,
                      size: 17,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 222,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: templates.length,
            separatorBuilder: (context, index) => const SizedBox(width: 12),
            itemBuilder: (context, index) => _TemplateCard(
              template: templates[index],
              onTap: () => onPreview(templates[index]),
            ),
          ),
        ),
      ],
    );
  }
}

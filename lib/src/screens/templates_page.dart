part of 'app_pages.dart';

class TemplatesPage extends StatefulWidget {
  const TemplatesPage({this.category, this.kind = 'docx', super.key});
  final String? category;
  final String kind;

  @override
  State<TemplatesPage> createState() => _TemplatesPageState();
}

class _TemplatesPageState extends State<TemplatesPage> {
  bool _busy = false;
  String _kind = 'docx';
  String _query = '';
  String? _categoryView;
  List<String> _recentIds = const [];

  @override
  void initState() {
    super.initState();
    _kind = widget.kind;
    _categoryView = widget.category;
    _loadRecentTemplates();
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
        bytes: LocalDocumentTemplateLibrary.bytes(template.id),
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
    final filtered = templates;
    final categories = templates
        .map((template) => template.category)
        .toSet()
        .toList();
    final recentTemplates = [
      for (final id in _recentIds)
        if (templates.any((template) => template.id == id))
          LocalDocumentTemplateLibrary.definition(id),
    ];
    final category = _categoryView;
    if (category != null) {
      final categoryTemplates = filtered
          .where((template) => template.category == category)
          .toList();
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Row(
            children: [
              IconButton(
                tooltip: l10n.close,
                onPressed: () =>
                    context.canPop() ? context.pop() : context.go('/templates'),
                icon: const AppIconifyMaterial(Icons.arrow_back),
              ),
              Expanded(
                child: Text(
                  category,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ),
            ],
          ),
          TextField(
            decoration: InputDecoration(
              hintText: l10n.search,
              prefixIcon: const AppIconifyMaterial(Icons.search),
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (categoryTemplates.isEmpty)
            AppEmptyState(
              icon: Icons.dashboard_outlined,
              title: l10n.templates,
              message: l10n.noFiles,
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent:
                    220 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 2),
                mainAxisExtent:
                    245 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 2),
                crossAxisSpacing: AppSpacing.md,
                mainAxisSpacing: AppSpacing.lg,
              ),
              itemCount: categoryTemplates.length,
              itemBuilder: (context, index) => _TemplateCard(
                template: categoryTemplates[index],
                onTap: () => _preview(categoryTemplates[index]),
              ),
            ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Text(l10n.templates, style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: AppSpacing.xs),
        Text(l10n.templatesMessage),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _busy ? null : _createBlank,
            icon: const AppIconifyMaterial(Icons.add),
            label: Text(l10n.blankDocument),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _TemplateKindChip(
                label: l10n.doc,
                kind: 'docx',
                selected: _kind == 'docx',
                onTap: () => setState(() => _kind = 'docx'),
                color: DocumentSemanticColor.word,
              ),
              _TemplateKindChip(
                label: l10n.sheet,
                kind: 'xlsx',
                selected: _kind == 'xlsx',
                onTap: () => setState(() => _kind = 'xlsx'),
                color: DocumentSemanticColor.sheet,
              ),
              _TemplateKindChip(
                label: l10n.slide,
                kind: 'pptx',
                selected: _kind == 'pptx',
                onTap: () => setState(() => _kind = 'pptx'),
                color: DocumentSemanticColor.slide,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          decoration: InputDecoration(
            hintText: l10n.search,
            prefixIcon: const AppIconifyMaterial(Icons.search),
          ),
          onChanged: (value) => setState(() => _query = value),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (recentTemplates.isNotEmpty) ...[
          Row(
            children: [
              Text(l10n.recent, style: Theme.of(context).textTheme.titleLarge),
              const Spacer(),
              Text(
                '${recentTemplates.length}',
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 245 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 2),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: recentTemplates.length,
              separatorBuilder: (context, index) =>
                  const SizedBox(width: AppSpacing.md),
              itemBuilder: (context, index) => _TemplateCard(
                template: recentTemplates[index],
                onTap: () => _preview(recentTemplates[index]),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
        if (filtered.isEmpty)
          AppEmptyState(
            icon: Icons.dashboard_outlined,
            title: l10n.templates,
            message: l10n.noFiles,
          ),
        for (final category in categories)
          if (filtered.any((template) => template.category == category)) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    category,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: TextButton(
                        onPressed: () => context.push(
                          '/templates/category/${Uri.encodeComponent(category)}?kind=$_kind',
                        ),
                        child: Text(l10n.viewAll),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              height:
                  245 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 2),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: filtered
                    .where((template) => template.category == category)
                    .length,
                separatorBuilder: (context, index) =>
                    const SizedBox(width: AppSpacing.md),
                itemBuilder: (context, index) {
                  final categoryTemplates = filtered
                      .where((template) => template.category == category)
                      .toList();
                  return _TemplateCard(
                    template: categoryTemplates[index],
                    onTap: () => _preview(categoryTemplates[index]),
                  );
                },
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
      ],
    );
  }
}

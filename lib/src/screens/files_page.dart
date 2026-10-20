part of 'app_pages.dart';

class FilesPage extends StatefulWidget {
  const FilesPage({super.key});

  @override
  State<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<FilesPage> {
  final _repository = LocalDocumentLibrary.instance.repository;
  List<FileItem> _items = const [];
  String _query = '';
  bool _favoritesOnly = false;
  SandboxFileService? _fileService;
  bool _isImporting = false;
  String _sort = 'Recent';
  String? _folder;
  Set<String> _folders = {};
  int _loadVersion = 0;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    final service = await LocalDocumentLibrary.instance.initialize();
    if (!mounted) return;
    _fileService = service;
    await _reload();
  }

  Future<void> _reload() async {
    final version = ++_loadVersion;
    final all = await _repository.list();
    final folders = all.map((f) => f.folderId).whereType<String>().toSet();
    final items = (await _repository.list(
      query: _query,
      favoritesOnly: _favoritesOnly,
      folderId: _folder,
    )).toList();
    items.sort((left, right) {
      return switch (_sort) {
        'Name' => left.name.toLowerCase().compareTo(right.name.toLowerCase()),
        'Size' => right.sizeBytes.compareTo(left.sizeBytes),
        _ => (right.lastOpenedAt ?? right.modifiedAt).compareTo(
          left.lastOpenedAt ?? left.modifiedAt,
        ),
      };
    });
    if (mounted && version == _loadVersion) {
      setState(() {
        _items = items;
        _folders = folders;
      });
    }
  }

  Future<void> _importFile() async {
    final service = _fileService;
    if (service == null || _isImporting) return;
    setState(() => _isImporting = true);
    try {
      final result = await FilePicker.pickFiles(
        allowMultiple: false,
        withData: true,
        type: FileType.custom,
        allowedExtensions: const [
          'docx',
          'xlsx',
          'pptx',
          'pdf',
          'jpg',
          'jpeg',
          'png',
        ],
      );
      if (result == null || result.files.isEmpty) return;
      final picked = result.files.single;
      final bytes =
          picked.bytes ??
          (picked.path == null ? null : await File(picked.path!).readAsBytes());
      if (bytes == null) return;
      final item = await service.importBytes(bytes: bytes, name: picked.name);
      await _repository.save(item);
      await LocalDocumentLibrary.instance.persistMetadata();
      await _reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).importFailed)),
        );
      }
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  Future<void> _toggleFavorite(FileItem item) async {
    await _repository.save(item.copyWith(isFavorite: !item.isFavorite));
    await LocalDocumentLibrary.instance.persistMetadata();
    await _reload();
  }

  Future<void> _open(FileItem item) async {
    await LocalDocumentLibrary.instance.markOpened(item);
    if (mounted) await context.push('/editor', extra: item);
    await _reload();
  }

  Future<void> _showMenu(FileItem item) async {
    await showLibraryFileActions(context, item);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Text(
          l10n.files,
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
            _reload();
          },
        ),
        const SizedBox(height: AppSpacing.md),
        _StorageProvidersCard(onImport: _importFile),
        const SizedBox(height: AppSpacing.md),
        Card(
          child: ListTile(
            leading: const Icon(Icons.folder_outlined),
            title: Text(l10n.appFolder),
            subtitle: Text('${_items.length} ${l10n.files.toLowerCase()}'),
            trailing: DropdownButton<String>(
              value: _sort,
              underline: const SizedBox.shrink(),
              items: [
                DropdownMenuItem(value: 'Recent', child: Text(l10n.recent)),
                DropdownMenuItem(value: 'Name', child: Text(l10n.nameLabel)),
                DropdownMenuItem(value: 'Size', child: Text(l10n.sizeLabel)),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() => _sort = value);
                _reload();
              },
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            ChoiceChip(
              label: Text(l10n.allFiles),
              selected: _folder == null,
              onSelected: (_) {
                setState(() => _folder = null);
                _reload();
              },
            ),
            for (final folder in _folders)
              ChoiceChip(
                label: Text(folder),
                selected: _folder == folder,
                onSelected: (_) {
                  setState(() => _folder = folder);
                  _reload();
                },
              ),
          ],
        ),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilterChip(
              label: Text(l10n.favorites),
              selected: _favoritesOnly,
              onSelected: (value) {
                _favoritesOnly = value;
                _reload();
              },
            ),
            FilledButton.icon(
              onPressed: _fileService == null || _isImporting
                  ? null
                  : _importFile,
              icon: const Icon(Icons.file_upload_outlined),
              label: Text(l10n.importFile),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        if (_items.isEmpty)
          AppEmptyState(
            icon: Icons.folder_open_outlined,
            title: l10n.files,
            message: _fileService == null ? l10n.loading : l10n.noFiles,
            action: _fileService == null
                ? null
                : FilledButton.icon(
                    onPressed: _importFile,
                    icon: const Icon(Icons.file_upload_outlined),
                    label: Text(l10n.importFile),
                  ),
          )
        else
          ..._items.map(
            (item) => _FilesListItem(
              item: item,
              onTap: () => _open(item),
              onFavorite: () => _toggleFavorite(item),
              onMenu: () => _showMenu(item),
            ),
          ),
      ],
    );
  }
}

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
    final items = (await _repository.list(
      query: _query,
      favoritesOnly: _favoritesOnly,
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
    if (mounted) setState(() => _items = items);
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
    if (mounted) context.push('/editor', extra: item);
  }

  Future<void> _showMenu(FileItem item) async {
    final l10n = AppLocalizations.of(context);
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.8,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                leading: const Icon(Icons.open_in_new),
                title: Text(l10n.open),
                onTap: () => Navigator.pop(context, 'open'),
              ),
              ListTile(
                leading: const Icon(Icons.drive_file_rename_outline),
                title: Text(l10n.rename),
                onTap: () => Navigator.pop(context, 'rename'),
              ),
              ListTile(
                leading: const Icon(Icons.copy_outlined),
                title: Text(l10n.duplicate),
                onTap: () => Navigator.pop(context, 'duplicate'),
              ),
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(l10n.fileInfo),
                onTap: () => Navigator.pop(context, 'info'),
              ),
              ListTile(
                leading: const Icon(Icons.ios_share_outlined),
                title: Text(l10n.shareTool),
                onTap: () => Navigator.pop(context, 'share'),
              ),
              ListTile(
                leading: const Icon(Icons.print_outlined),
                title: Text(l10n.printTool),
                onTap: () => Navigator.pop(context, 'print'),
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: Text(
                  l10n.delete,
                  style: const TextStyle(color: Colors.red),
                ),
                onTap: () => Navigator.pop(context, 'delete'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'open') await _open(item);
    if (!mounted) return;
    if (action == 'info') {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(item.name),
          content: Text(
            '${item.type.name.toUpperCase()}\n${item.sizeBytes} bytes\n${item.modifiedAt}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.close),
            ),
          ],
        ),
      );
    }
    if (action == 'rename') await _rename(item);
    if (action == 'duplicate') await _duplicate(item);
    if (action == 'share') await _printOrShare(item, share: true);
    if (action == 'print') await _printOrShare(item, share: false);
    if (action == 'delete') {
      final service = _fileService;
      if (service != null) await service.delete(item);
      await _repository.delete(item.id);
      await LocalDocumentLibrary.instance.persistMetadata();
      await _reload();
    }
  }

  Future<void> _rename(FileItem item) async {
    final controller = TextEditingController(text: item.name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context).rename),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: Text(AppLocalizations.of(context).save),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || name == null || name.isEmpty || name == item.name) return;
    final location = item.location;
    if (location is SandboxLocation) {
      final oldFile = File(location.path);
      final newPath = '${oldFile.parent.path}${Platform.pathSeparator}$name';
      await oldFile.rename(newPath);
      await _repository.save(
        item.copyWith(
          name: name,
          location: SandboxLocation(newPath),
          sizeBytes: await File(newPath).length(),
        ),
      );
      await LocalDocumentLibrary.instance.persistMetadata();
      await _reload();
    }
  }

  Future<void> _duplicate(FileItem item) async {
    final location = item.location;
    final service = _fileService;
    if (location is! SandboxLocation || service == null) return;
    final copy = await service.importBytes(
      bytes: await File(location.path).readAsBytes(),
      name: item.name,
    );
    await _repository.save(copy);
    await LocalDocumentLibrary.instance.persistMetadata();
    await _reload();
  }

  Future<void> _printOrShare(FileItem item, {required bool share}) async {
    final location = item.location;
    if (item.type != DocumentFileType.pdf || location is! SandboxLocation) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Printing and sharing require a PDF.')),
        );
      }
      return;
    }
    final bytes = await File(location.path).readAsBytes();
    if (share) {
      await Printing.sharePdf(bytes: bytes, filename: item.name);
    } else {
      await Printing.layoutPdf(onLayout: (_) async => bytes);
    }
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
            hintText: l10n.files,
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
              items: const [
                DropdownMenuItem(value: 'Recent', child: Text('Recent')),
                DropdownMenuItem(value: 'Name', child: Text('Name')),
                DropdownMenuItem(value: 'Size', child: Text('Size')),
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
        Row(
          children: [
            FilterChip(
              label: Text(l10n.favorites),
              selected: _favoritesOnly,
              onSelected: (value) {
                _favoritesOnly = value;
                _reload();
              },
            ),
            const Spacer(),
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

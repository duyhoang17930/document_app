import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/engines/scan/engine_scan.dart';
import 'package:document_app/features/settings/settings.dart';

import '../app.dart';
import '../l10n/app_localizations.dart';
import '../services/local_document_library.dart';
import '../services/offline_document_tool_service.dart';
import '../services/tool_file_picker.dart';
import '../services/tool_output_store.dart';
import 'scan_ocr_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<FileItem> _recent = const [];
  String _query = '';
  bool _favoritesOnly = false;
  bool _grid = false;
  DocumentFileType? _type;
  bool _selecting = false;
  final Set<String> _selected = <String>{};

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    await LocalDocumentLibrary.instance.initialize();
    final recent = await LocalDocumentLibrary.instance.repository.list(
      query: _query,
      favoritesOnly: _favoritesOnly,
      type: _type,
    );
    if (mounted) setState(() => _recent = recent);
  }

  Future<void> _open(FileItem item) async {
    await LocalDocumentLibrary.instance.markOpened(item);
    if (mounted) context.push('/editor', extra: item);
  }

  Future<void> _toggleFavorite(FileItem item) async {
    await LocalDocumentLibrary.instance.repository.save(
      item.copyWith(isFavorite: !item.isFavorite),
    );
    await LocalDocumentLibrary.instance.persistMetadata();
    await _loadRecent();
  }

  Future<void> _delete(FileItem item) async {
    final service = LocalDocumentLibrary.instance.fileService;
    if (service != null) await service.delete(item);
    await LocalDocumentLibrary.instance.repository.delete(item.id);
    await LocalDocumentLibrary.instance.persistMetadata();
    await _loadRecent();
  }

  Future<void> _showFileMenu(FileItem item) async {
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
    if (!mounted || action == null) return;
    switch (action) {
      case 'open':
        await _open(item);
      case 'rename':
        await _rename(item);
      case 'duplicate':
        await _duplicate(item);
      case 'info':
        await _showInfo(item);
      case 'share':
        await _printOrShare(item, share: true);
      case 'print':
        await _printOrShare(item, share: false);
      case 'delete':
        await _confirmDelete(item);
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
      await LocalDocumentLibrary.instance.repository.save(
        item.copyWith(
          name: name,
          location: SandboxLocation(newPath),
          sizeBytes: await File(newPath).length(),
        ),
      );
      await LocalDocumentLibrary.instance.persistMetadata();
      await _loadRecent();
    }
  }

  Future<void> _duplicate(FileItem item) async {
    final location = item.location;
    final service = LocalDocumentLibrary.instance.fileService;
    if (location is! SandboxLocation || service == null) return;
    final copy = await service.importBytes(
      bytes: await File(location.path).readAsBytes(),
      name: item.name,
    );
    await LocalDocumentLibrary.instance.repository.save(copy);
    await LocalDocumentLibrary.instance.persistMetadata();
    await _loadRecent();
  }

  Future<void> _confirmDelete(FileItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context).delete),
        content: Text(AppLocalizations.of(context).deleteConfirmation),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(AppLocalizations.of(context).delete),
          ),
        ],
      ),
    );
    if (confirmed == true) await _delete(item);
  }

  Future<void> _showInfo(FileItem item) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(item.name),
      content: Text(
        '${item.type.name.toUpperCase()}\n${item.sizeBytes} bytes\n${item.modifiedAt}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(AppLocalizations.of(context).close),
        ),
      ],
    ),
  );

  Future<void> _showFilter() async {
    final result = await showModalBottomSheet<_FilterResult>(
      context: context,
      showDragHandle: true,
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

  void _selectAll() {
    setState(() {
      if (_selected.length == _recent.length) {
        _selected.clear();
      } else {
        _selected
          ..clear()
          ..addAll(_recent.map((item) => item.id));
      }
    });
  }

  Future<void> _bulkDelete() async {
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
      _showMessage('Select a PDF to print.');
      return;
    }
    await Printing.layoutPdf(
      onLayout: (_) =>
          File((item.location as SandboxLocation).path).readAsBytes(),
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
      _showMessage('Select a PDF to share.');
      return;
    }
    await Printing.sharePdf(
      bytes: await File((item.location as SandboxLocation).path).readAsBytes(),
      filename: item.name,
    );
  }

  Future<void> _printOrShare(FileItem item, {required bool share}) async {
    final location = item.location;
    if (item.type != DocumentFileType.pdf || location is! SandboxLocation) {
      _showMessage('Printing and sharing require a PDF.');
      return;
    }
    final bytes = await File(location.path).readAsBytes();
    if (share) {
      await Printing.sharePdf(bytes: bytes, filename: item.name);
    } else {
      await Printing.layoutPdf(onLayout: (_) async => bytes);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Text(
          l10n.workspaceTitle,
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
            _loadRecent();
          },
        ),
        const SizedBox(height: AppSpacing.lg),
        _RecentToolsCard(onViewAll: () => context.go('/tools')),
        const SizedBox(height: AppSpacing.lg),
        Row(
          children: [
            ChoiceChip(
              label: Text(l10n.recent),
              selected: !_favoritesOnly,
              onSelected: (_) {
                setState(() => _favoritesOnly = false);
                _loadRecent();
              },
            ),
            const SizedBox(width: AppSpacing.sm),
            ChoiceChip(
              label: Text(l10n.favorites),
              selected: _favoritesOnly,
              onSelected: (_) {
                setState(() => _favoritesOnly = true);
                _loadRecent();
              },
            ),
            const Spacer(),
            IconButton(
              tooltip: l10n.filter,
              onPressed: _showFilter,
              icon: const Icon(Icons.tune_outlined),
            ),
            IconButton(
              tooltip: l10n.toggleView,
              onPressed: () => setState(() => _grid = !_grid),
              icon: Icon(
                _grid ? Icons.view_list_outlined : Icons.grid_view_outlined,
              ),
            ),
            IconButton(
              tooltip: l10n.select,
              onPressed: () => setState(() {
                _selecting = !_selecting;
                _selected.clear();
              }),
              icon: const Icon(Icons.check_circle_outline),
            ),
          ],
        ),
        if (_selecting)
          AppSurface(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Row(
              children: [
                Text('${l10n.selected} ${_selected.length}'),
                const Spacer(),
                TextButton(onPressed: _selectAll, child: Text(l10n.selectAll)),
                TextButton(
                  onPressed: () => setState(() {
                    _selecting = false;
                    _selected.clear();
                  }),
                  child: Text(l10n.done),
                ),
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        if (_recent.isEmpty)
          AppEmptyState(
            icon: Icons.description_outlined,
            title: l10n.recentDocuments,
            message: l10n.noRecentDocuments,
          )
        else if (_grid)
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 180,
              mainAxisExtent: 150,
              crossAxisSpacing: AppSpacing.md,
              mainAxisSpacing: AppSpacing.md,
            ),
            itemCount: _recent.length,
            itemBuilder: (context, index) => _FileGridCard(
              item: _recent[index],
              selected: _selected.contains(_recent[index].id),
              selecting: _selecting,
              onTap: () => _selecting
                  ? _toggleSelection(_recent[index].id)
                  : _open(_recent[index]),
              onFavorite: () => _toggleFavorite(_recent[index]),
              onMenu: () => _showFileMenu(_recent[index]),
            ),
          )
        else
          ..._recent.map(
            (item) => _FileListCard(
              item: item,
              selected: _selected.contains(item.id),
              selecting: _selecting,
              onTap: () => _selecting ? _toggleSelection(item.id) : _open(item),
              onFavorite: () => _toggleFavorite(item),
              onMenu: () => _showFileMenu(item),
            ),
          ),
        if (_selecting && _selected.isNotEmpty)
          Card(
            child: OverflowBar(
              children: [
                Text('${l10n.selected} ${_selected.length}'),
                TextButton.icon(
                  onPressed: _bulkDelete,
                  icon: const Icon(Icons.delete_outline),
                  label: Text(l10n.delete),
                ),
                TextButton.icon(
                  onPressed: _bulkPrint,
                  icon: const Icon(Icons.print_outlined),
                  label: Text(l10n.printTool),
                ),
                TextButton.icon(
                  onPressed: _bulkShare,
                  icon: const Icon(Icons.ios_share_outlined),
                  label: Text(l10n.shareTool),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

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

class ToolsPage extends StatefulWidget {
  const ToolsPage({super.key});

  @override
  State<ToolsPage> createState() => _ToolsPageState();
}

class _ToolsPageState extends State<ToolsPage> {
  bool _busy = false;
  String _toolFilter = 'All Tools';

  Future<void> _run(String action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final library = LocalDocumentLibrary.instance;
      final service = await library.initialize();
      if (service == null) throw StateError('Local storage is unavailable.');
      final now = DateTime.now();
      final String name;
      final List<int> bytes;
      switch (action) {
        case 'scan':
          final pages = await const CunningScannerService().scan();
          if (pages.isEmpty) return;
          if (mounted) context.push('/scan-review', extra: pages);
          return;
        case 'createPdf':
          bytes = await const DefaultPdfExportService().createBlankDocument(
            title: 'DocumentApp PDF',
          );
          name = 'Document-${now.millisecondsSinceEpoch}.pdf';
        default:
          _showUnsupported(action);
          return;
      }
      if (action == 'createPdf') {
        if (mounted) {
          await context.push(
            '/tool-preview',
            extra: ToolOutputDraft(
              primary: ToolOutputPart(
                bytes: Uint8List.fromList(bytes),
                type: DocumentFileType.pdf,
                name: name,
              ),
            ),
          );
        }
        return;
      }
      final item = await service.importBytes(bytes: bytes, name: name);
      await library.repository.save(item);
      if (mounted) context.push('/result', extra: item);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not complete this action: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showUnsupported(String action) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$action is not available offline yet.')),
    );
  }

  void _openTool(_ToolSpec tool) {
    if (tool.action == 'scan' || tool.action == 'createPdf') {
      _run(tool.action);
      return;
    }
    context.push(
      '/tool-input',
      extra: ToolInputArgs(action: tool.action, label: tool.label),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tools = [
      _ToolSpec(
        Icons.description_outlined,
        'Word to PDF',
        'wordToPdf',
        DocumentSemanticColor.word,
        'Conversion',
      ),
      _ToolSpec(
        Icons.table_chart_outlined,
        'Excel to PDF',
        'excelToPdf',
        DocumentSemanticColor.sheet,
        'Conversion',
      ),
      _ToolSpec(
        Icons.slideshow_outlined,
        'PPT to PDF',
        'pptToPdf',
        DocumentSemanticColor.slide,
        'Conversion',
      ),
      _ToolSpec(
        Icons.picture_as_pdf_outlined,
        'PDF to Word',
        'pdfToWord',
        DocumentSemanticColor.pdf,
        'Conversion',
      ),
      _ToolSpec(
        Icons.image_outlined,
        'PDF to image',
        'pdfToImage',
        DocumentSemanticColor.image,
        'Conversion',
      ),
      _ToolSpec(
        Icons.photo_library_outlined,
        'Images to PDF',
        'imageToPdf',
        DocumentSemanticColor.image,
        'Conversion',
      ),
      _ToolSpec(
        Icons.document_scanner_outlined,
        l10n.scanDocument,
        'scan',
        DocumentSemanticColor.image,
        'PDF Tools',
      ),
      _ToolSpec(
        Icons.edit_note_outlined,
        'Annotate',
        'annotate',
        DocumentSemanticColor.pdf,
        'PDF Tools',
      ),
      _ToolSpec(
        Icons.draw_outlined,
        'Sign',
        'sign',
        DocumentSemanticColor.slide,
        'PDF Tools',
      ),
      _ToolSpec(
        Icons.merge_type_outlined,
        'Merge PDF',
        'merge',
        DocumentSemanticColor.pdf,
        'PDF Tools',
      ),
      _ToolSpec(
        Icons.call_split_outlined,
        'Split PDF',
        'split',
        DocumentSemanticColor.pdf,
        'PDF Tools',
      ),
      _ToolSpec(
        Icons.lock_outline,
        'Lock PDF',
        'lock',
        DocumentSemanticColor.sheet,
        'PDF Tools',
      ),
      _ToolSpec(
        Icons.lock_open_outlined,
        'Unlock PDF',
        'unlock',
        DocumentSemanticColor.slide,
        'PDF Tools',
      ),
      _ToolSpec(
        Icons.print_outlined,
        l10n.printTool,
        'print',
        DocumentSemanticColor.sheet,
        'Other Tools',
      ),
      _ToolSpec(
        Icons.ios_share_outlined,
        l10n.shareTool,
        'share',
        DocumentSemanticColor.slide,
        'Other Tools',
      ),
      _ToolSpec(
        Icons.archive_outlined,
        'Compress files',
        'compress',
        DocumentSemanticColor.sheet,
        'Other Tools',
      ),
      _ToolSpec(
        Icons.text_snippet_outlined,
        'OCR image/PDF',
        'ocr',
        DocumentSemanticColor.image,
        'Other Tools',
      ),
    ];
    final groups = ['Conversion', 'PDF Tools', 'Other Tools'];
    final visibleTools = tools
        .where(
          (tool) => _toolFilter == 'All Tools' || tool.group == _toolFilter,
        )
        .toList();
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final filter in ['All Tools', ...groups])
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.sm),
                  child: ChoiceChip(
                    label: Text(filter),
                    selected: _toolFilter == filter,
                    onSelected: (_) => setState(() => _toolFilter = filter),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        for (final group in groups)
          if (_toolFilter == 'All Tools' || _toolFilter == group) ...[
            Text(group, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.sm),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 180,
                mainAxisExtent: 135,
                crossAxisSpacing: AppSpacing.md,
                mainAxisSpacing: AppSpacing.md,
              ),
              itemCount: visibleTools
                  .where((tool) => tool.group == group)
                  .length,
              itemBuilder: (context, index) {
                final groupTools = visibleTools
                    .where((tool) => tool.group == group)
                    .toList();
                final tool = groupTools[index];
                return Card(
                  child: InkWell(
                    borderRadius: AppRadius.card,
                    onTap: () {
                      _openTool(tool);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _ColoredIcon(
                            icon: tool.icon,
                            color: tool.color.resolve(
                              Theme.of(context).colorScheme,
                            ),
                          ),
                          Text(
                            tool.label,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
      ],
    );
  }
}

final class ToolInputArgs {
  const ToolInputArgs({required this.action, required this.label});

  final String action;
  final String label;
}

class ToolInputPage extends StatefulWidget {
  const ToolInputPage({required this.args, super.key});

  final ToolInputArgs args;

  @override
  State<ToolInputPage> createState() => _ToolInputPageState();
}

class _ToolInputPageState extends State<ToolInputPage> {
  List<FileItem> _items = const [];
  final Set<String> _selected = <String>{};
  String _query = '';
  String _sort = 'Recent';
  bool _loading = true;
  bool _busy = false;
  bool _cancelRequested = false;
  String? _progressLabel;

  bool get _multiSelect =>
      const {'merge', 'imageToPdf', 'compress'}.contains(widget.args.action);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final library = LocalDocumentLibrary.instance;
    await library.initialize();
    final all = await library.repository.list();
    final items =
        all
            .where(_accepts)
            .where(
              (item) => item.name.toLowerCase().contains(_query.toLowerCase()),
            )
            .toList()
          ..sort((left, right) {
            return switch (_sort) {
              'Name' => left.name.toLowerCase().compareTo(
                right.name.toLowerCase(),
              ),
              'Size' => right.sizeBytes.compareTo(left.sizeBytes),
              _ => (right.lastOpenedAt ?? right.modifiedAt).compareTo(
                left.lastOpenedAt ?? left.modifiedAt,
              ),
            };
          });
    if (mounted) {
      setState(() {
        _items = items;
        _loading = false;
      });
    }
  }

  bool _accepts(FileItem item) {
    return switch (widget.args.action) {
      'wordToPdf' => item.type == DocumentFileType.docx,
      'excelToPdf' => item.type == DocumentFileType.xlsx,
      'pptToPdf' => item.type == DocumentFileType.pptx,
      'imageToPdf' => item.type == DocumentFileType.image,
      'pdfToWord' ||
      'pdfToImage' ||
      'merge' ||
      'split' ||
      'annotate' ||
      'sign' ||
      'lock' ||
      'unlock' => item.type == DocumentFileType.pdf,
      'print' || 'share' => item.type != DocumentFileType.unknown,
      'compress' => true,
      'ocr' =>
        item.type == DocumentFileType.image ||
            item.type == DocumentFileType.pdf,
      _ => false,
    };
  }

  ToolFilePickerSpec get _pickerSpec => switch (widget.args.action) {
    'wordToPdf' => const ToolFilePickerSpec(types: {DocumentFileType.docx}),
    'excelToPdf' => const ToolFilePickerSpec(types: {DocumentFileType.xlsx}),
    'pptToPdf' => const ToolFilePickerSpec(types: {DocumentFileType.pptx}),
    'imageToPdf' => const ToolFilePickerSpec(
      types: {DocumentFileType.image},
      allowMultiple: true,
    ),
    'pdfToWord' ||
    'pdfToImage' ||
    'merge' ||
    'split' ||
    'annotate' ||
    'sign' ||
    'lock' ||
    'unlock' => ToolFilePickerSpec(
      types: const {DocumentFileType.pdf},
      allowMultiple: widget.args.action == 'merge',
    ),
    'print' || 'share' => const ToolFilePickerSpec(
      types: {
        DocumentFileType.pdf,
        DocumentFileType.docx,
        DocumentFileType.xlsx,
        DocumentFileType.pptx,
        DocumentFileType.image,
      },
    ),
    'compress' => const ToolFilePickerSpec(
      types: {
        DocumentFileType.docx,
        DocumentFileType.xlsx,
        DocumentFileType.pptx,
        DocumentFileType.pdf,
        DocumentFileType.image,
        DocumentFileType.unknown,
      },
      allowUnknown: true,
      allowMultiple: true,
    ),
    'ocr' => const ToolFilePickerSpec(
      types: {DocumentFileType.image, DocumentFileType.pdf},
    ),
    _ => const ToolFilePickerSpec(types: {}),
  };

  void _select(FileItem item) {
    setState(() {
      if (_multiSelect) {
        if (!_selected.add(item.id)) _selected.remove(item.id);
      } else {
        _selected
          ..clear()
          ..add(item.id);
      }
    });
  }

  Future<void> _execute() async {
    if (_busy || _selected.isEmpty) return;
    final items = [
      for (final id in _selected) ..._items.where((item) => item.id == id),
    ];
    if (!_multiSelect && items.length != 1) return;
    setState(() {
      _busy = true;
      _cancelRequested = false;
      _progressLabel = 'Preparing PDF…';
    });
    try {
      if (await LocalDocumentLibrary.instance.initialize() == null) {
        throw StateError('Local storage is unavailable.');
      }
      final tool = const OfflineDocumentToolService();
      switch (widget.args.action) {
        case 'annotate':
        case 'sign':
          await tool.validateInput(
            items.single,
            allowedTypes: const {DocumentFileType.pdf},
          );
          if (mounted) {
            context.pop();
            context.push('/editor', extra: items.single);
          }
          return;
        case 'lock':
          final credentials = await _promptLockCredentials();
          if (credentials == null) return;
          final bytes = await tool.lockPdf(
            items.single,
            userPassword: credentials.$1,
            ownerPassword: credentials.$2,
            options: credentials.$3,
          );
          await _showOutput(
            ToolOutputPart(
              bytes: bytes,
              type: DocumentFileType.pdf,
              name: '${_withoutExtension(items.single.name)}-locked.pdf',
            ),
          );
          return;
        case 'unlock':
          final password = await _promptPassword(
            locking: false,
            title: 'Unlock PDF',
            allowEmpty: false,
          );
          if (password == null) return;
          final bytes = await tool.unlockPdf(items.single, password: password);
          await _showOutput(
            ToolOutputPart(
              bytes: bytes,
              type: DocumentFileType.pdf,
              name: '${_withoutExtension(items.single.name)}-unlocked.pdf',
            ),
          );
          return;
        case 'imageToPdf':
          final bytes = await tool.imagesToPdf(
            items,
            onProgress: _updateProgress,
            isCancelled: () => _cancelRequested,
          );
          await _showOutput(
            ToolOutputPart(
              bytes: bytes,
              type: DocumentFileType.pdf,
              name: 'Images-${DateTime.now().millisecondsSinceEpoch}.pdf',
            ),
          );
          return;
        case 'wordToPdf':
        case 'excelToPdf':
        case 'pptToPdf':
          final source = items.single;
          _setProgress('Converting document…');
          final bytes = await tool.officeToPdf(source);
          await _showOutput(
            ToolOutputPart(
              bytes: bytes,
              type: DocumentFileType.pdf,
              name: '${_withoutExtension(source.name)}.pdf',
            ),
          );
          return;
        case 'pdfToWord':
          final source = items.single;
          final bytes = await tool.pdfToWord(source);
          await _showOutput(
            ToolOutputPart(
              bytes: bytes,
              type: DocumentFileType.docx,
              name: '${_withoutExtension(source.name)}.docx',
            ),
          );
          return;
        case 'pdfToImage':
          final source = items.single;
          final bytes = await tool.pdfToImage(source);
          await _showOutput(
            ToolOutputPart(
              bytes: bytes,
              type: DocumentFileType.image,
              name: '${_withoutExtension(source.name)}-page-1.png',
            ),
          );
          return;
        case 'merge':
          final ordered = await _chooseMergeOrder(items);
          if (ordered == null) return;
          final bytes = await tool.mergePdfs(
            ordered,
            onProgress: _updateProgress,
            isCancelled: () => _cancelRequested,
          );
          await _showOutput(
            ToolOutputPart(
              bytes: bytes,
              type: DocumentFileType.pdf,
              name: 'Merged-${DateTime.now().millisecondsSinceEpoch}.pdf',
            ),
          );
          return;
        case 'split':
          final source = items.single;
          final splitOptions = await _promptSplitOptions();
          if (splitOptions == null) return;
          final pages = await tool.splitPdf(
            source,
            startPage: splitOptions.$1,
            endPage: splitOptions.$2,
            password: splitOptions.$3,
            onProgress: _updateProgress,
            isCancelled: () => _cancelRequested,
          );
          await _showOutput(
            ToolOutputPart(
              bytes: pages.first,
              type: DocumentFileType.pdf,
              name: '${_withoutExtension(source.name)}-page-1.pdf',
            ),
            more: [
              for (var index = 1; index < pages.length; index++)
                ToolOutputPart(
                  bytes: pages[index],
                  type: DocumentFileType.pdf,
                  name:
                      '${_withoutExtension(source.name)}-page-${index + 1}.pdf',
                ),
            ],
          );
          return;
        case 'print':
        case 'share':
          final source = items.single;
          final bytes = await tool.printablePdf(
            source,
            onProgress: _updateProgress,
          );
          await _showOutput(
            ToolOutputPart(
              bytes: bytes,
              type: DocumentFileType.pdf,
              name: source.type == DocumentFileType.pdf
                  ? source.name
                  : '${_withoutExtension(source.name)}.pdf',
            ),
          );
          return;
        case 'compress':
          final bytes = await tool.compressFiles(
            items,
            onProgress: _updateProgress,
            isCancelled: () => _cancelRequested,
          );
          await _showOutput(
            ToolOutputPart(
              bytes: bytes,
              type: DocumentFileType.unknown,
              name: 'Archive-${DateTime.now().millisecondsSinceEpoch}.zip',
            ),
          );
          return;
        case 'ocr':
          final source = items.single;
          final sourceBytes = await tool.readBytes(source);
          final ocrService = const OfflineOcrService();
          if (!ocrService.isSupported) {
            throw const OcrFailure(
              'Offline OCR is supported on Android and iOS only.',
            );
          }
          final pages = source.type == DocumentFileType.pdf
              ? await ocrService.rasterizePdf(
                  sourceBytes,
                  onProgress: _updateProgress,
                  isCancelled: () => _cancelRequested,
                )
              : [
                  OcrImagePage(
                    bytes: sourceBytes,
                    name: source.name,
                    pageIndex: 0,
                  ),
                ];
          if (mounted) {
            await context.push(
              '/ocr-review',
              extra: OcrReviewArgs(
                pages: pages,
                baseName: _withoutExtension(source.name),
              ),
            );
          }
          return;
      }
    } on PdfToolCancelled {
      if (mounted) _showMessage('PDF operation cancelled.');
    } catch (error) {
      if (mounted) _showMessage('Could not complete the tool: $error');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progressLabel = null;
        });
      }
    }
  }

  String _withoutExtension(String value) =>
      value.replaceFirst(RegExp(r'\.[^.]+$'), '');

  void _setProgress(String message) {
    if (mounted) setState(() => _progressLabel = message);
  }

  Future<void> _showOutput(
    ToolOutputPart primary, {
    List<ToolOutputPart> more = const [],
  }) async {
    if (!mounted) return;
    await context.push(
      '/tool-preview',
      extra: ToolOutputDraft(primary: primary, more: more),
    );
  }

  void _updateProgress(int completed, int total) {
    if (!mounted) return;
    setState(() {
      _progressLabel = total > 0
          ? 'Processing $completed of $total…'
          : 'Processing…';
    });
  }

  Future<List<FileItem>?> _chooseMergeOrder(List<FileItem> items) async {
    final ordered = List<FileItem>.from(items);
    return showDialog<List<FileItem>>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Arrange merge order'),
              content: SizedBox(
                width: 420,
                height: 320,
                child: ReorderableListView.builder(
                  itemCount: ordered.length,
                  onReorder: (oldIndex, newIndex) {
                    setDialogState(() {
                      if (newIndex > oldIndex) newIndex--;
                      final item = ordered.removeAt(oldIndex);
                      ordered.insert(newIndex, item);
                    });
                  },
                  itemBuilder: (context, index) {
                    final item = ordered[index];
                    return ListTile(
                      key: ValueKey(item.id),
                      leading: Text('${index + 1}'),
                      title: Text(item.name),
                      trailing: const Icon(Icons.drag_handle),
                    );
                  },
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(
                    dialogContext,
                    List<FileItem>.from(ordered),
                  ),
                  child: const Text('Merge'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<(int?, int?, String)?> _promptSplitOptions() async {
    final startController = TextEditingController();
    final endController = TextEditingController();
    final passwordController = TextEditingController();
    var everyPage = true;
    var obscure = true;
    String? error;
    final result = await showDialog<(int?, int?, String)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Split PDF'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Create one PDF per page'),
                    value: everyPage,
                    onChanged: (value) => setDialogState(() {
                      everyPage = value;
                      error = null;
                    }),
                  ),
                  if (!everyPage)
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: startController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Start page',
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: TextField(
                            controller: endController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'End page',
                            ),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: passwordController,
                    obscureText: obscure,
                    decoration: InputDecoration(
                      labelText: 'PDF password (optional)',
                      suffixIcon: IconButton(
                        onPressed: () =>
                            setDialogState(() => obscure = !obscure),
                        icon: Icon(
                          obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.sm),
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (everyPage) {
                    Navigator.pop(dialogContext, (
                      null,
                      null,
                      passwordController.text,
                    ));
                    return;
                  }
                  final start = int.tryParse(startController.text.trim());
                  final end = int.tryParse(endController.text.trim());
                  if (start == null ||
                      end == null ||
                      start < 1 ||
                      end < start) {
                    setDialogState(
                      () => error = 'Enter a valid inclusive page range.',
                    );
                    return;
                  }
                  Navigator.pop(dialogContext, (
                    start,
                    end,
                    passwordController.text,
                  ));
                },
                child: const Text('Split'),
              ),
            ],
          );
        },
      ),
    );
    startController.dispose();
    endController.dispose();
    passwordController.dispose();
    return result;
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<(String, String?, PdfLockOptions)?> _promptLockCredentials() async {
    final userController = TextEditingController();
    final ownerController = TextEditingController();
    var obscureUser = true;
    var obscureOwner = true;
    var allowPrinting = true;
    var allowCopying = false;
    var allowEditing = false;
    var allowAnnotations = false;
    final result = await showDialog<(String, String?, PdfLockOptions)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Lock PDF'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: userController,
                  obscureText: obscureUser,
                  autofocus: true,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: InputDecoration(
                    labelText: 'User password *',
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setDialogState(() => obscureUser = !obscureUser),
                      icon: Icon(
                        obscureUser
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: ownerController,
                  obscureText: obscureOwner,
                  decoration: InputDecoration(
                    labelText: 'Owner password (optional)',
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setDialogState(() => obscureOwner = !obscureOwner),
                      icon: Icon(
                        obscureOwner
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Allow printing'),
                  value: allowPrinting,
                  onChanged: (value) =>
                      setDialogState(() => allowPrinting = value ?? false),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Allow copying'),
                  value: allowCopying,
                  onChanged: (value) =>
                      setDialogState(() => allowCopying = value ?? false),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Allow content editing'),
                  value: allowEditing,
                  onChanged: (value) =>
                      setDialogState(() => allowEditing = value ?? false),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Allow annotations'),
                  value: allowAnnotations,
                  onChanged: (value) =>
                      setDialogState(() => allowAnnotations = value ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: userController.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(dialogContext, (
                      userController.text,
                      ownerController.text.trim().isEmpty
                          ? null
                          : ownerController.text,
                      PdfLockOptions(
                        allowPrinting: allowPrinting,
                        allowCopying: allowCopying,
                        allowEditing: allowEditing,
                        allowAnnotations: allowAnnotations,
                      ),
                    )),
              child: const Text('Lock'),
            ),
          ],
        ),
      ),
    );
    userController.dispose();
    ownerController.dispose();
    return result;
  }

  Future<String?> _promptPassword({
    required bool locking,
    required String title,
    required bool allowEmpty,
  }) async {
    final controller = TextEditingController();
    var obscure = true;
    final password = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: Text(title),
            content: TextField(
              controller: controller,
              obscureText: obscure,
              autofocus: true,
              onChanged: (_) => setDialogState(() {}),
              decoration: InputDecoration(
                hintText: 'Password',
                suffixIcon: IconButton(
                  tooltip: obscure ? 'Show password' : 'Hide password',
                  onPressed: () => setDialogState(() => obscure = !obscure),
                  icon: Icon(
                    obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: !allowEmpty && controller.text.trim().isEmpty
                    ? null
                    : () => Navigator.pop(context, controller.text),
                child: Text(locking ? 'Complete' : 'Continue'),
              ),
            ],
          );
        },
      ),
    );
    controller.dispose();
    return password;
  }

  Future<void> _pickExternal() async {
    try {
      await const ToolFilePicker().pickFromDevice(_pickerSpec);
      await _load();
    } catch (error) {
      if (mounted) _showMessage('Could not add file: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedCount = _selected.length;
    return Scaffold(
      appBar: AppBar(title: Text(widget.args.label)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
          ? const AppEmptyState(
              icon: Icons.folder_open_outlined,
              title: 'No matching local files',
              message: 'Import or create a supported file, then try again.',
            )
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                TextField(
                  decoration: InputDecoration(
                    hintText: AppLocalizations.of(context).search,
                    prefixIcon: const Icon(Icons.search),
                  ),
                  onChanged: (value) {
                    _query = value;
                    _load();
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _pickExternal,
                        icon: const Icon(Icons.cloud_upload_outlined),
                        label: const Text('Add from device or iCloud'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    DropdownButton<String>(
                      value: _sort,
                      items: const [
                        DropdownMenuItem(
                          value: 'Recent',
                          child: Text('Recent'),
                        ),
                        DropdownMenuItem(value: 'Name', child: Text('Name')),
                        DropdownMenuItem(value: 'Size', child: Text('Size')),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() => _sort = value);
                        _load();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  _multiSelect
                      ? 'Select two or more PDF files.'
                      : 'Select a local file to continue.',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: AppSpacing.md),
                for (final item in _items)
                  Card(
                    child: ListTile(
                      leading: _DocumentTypeIcon(item.type),
                      title: Text(item.name),
                      subtitle: Text('${item.sizeBytes} bytes'),
                      trailing: _multiSelect
                          ? Checkbox(
                              value: _selected.contains(item.id),
                              onChanged: (_) => _select(item),
                            )
                          : Icon(
                              _selected.contains(item.id)
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_unchecked,
                              color: _selected.contains(item.id)
                                  ? Theme.of(context).colorScheme.primary
                                  : null,
                            ),
                      onTap: () => _select(item),
                    ),
                  ),
                const SizedBox(height: AppSpacing.md),
                FilledButton.icon(
                  onPressed: _busy
                      ? () => setState(() => _cancelRequested = true)
                      : _selected.isEmpty
                      ? null
                      : _execute,
                  icon: _busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.play_arrow_outlined),
                  label: Text(
                    _busy
                        ? (_progressLabel ?? 'Cancel')
                        : _multiSelect
                        ? 'Continue with $selectedCount files'
                        : 'Continue',
                  ),
                ),
              ],
            ),
    );
  }
}

class TemplatesPage extends StatefulWidget {
  const TemplatesPage({super.key});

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
            icon: const Icon(Icons.add),
            label: Text(AppLocalizations.of(context).create),
          ),
        ],
      ),
    );
    if (create == true && mounted) await _create(template);
  }

  Future<void> _create(LocalTemplateDefinition template) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final library = LocalDocumentLibrary.instance;
      final service = await library.initialize();
      if (service == null) throw StateError('Local storage is unavailable.');
      final item = await service.importBytes(
        bytes: LocalDocumentTemplateLibrary.bytes(template.id),
        name: '${template.fileName}.${template.extension}',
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
      if (mounted) context.push('/editor', extra: item);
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
                onPressed: () => setState(() => _categoryView = null),
                icon: const Icon(Icons.arrow_back),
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
              prefixIcon: const Icon(Icons.search),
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
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 190,
                mainAxisExtent: 245,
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
        const SizedBox(height: AppSpacing.lg),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _TemplateKindChip(
                label: 'Docs',
                kind: 'docx',
                selected: _kind == 'docx',
                onTap: () => setState(() => _kind = 'docx'),
                color: DocumentSemanticColor.word,
              ),
              _TemplateKindChip(
                label: 'Sheets',
                kind: 'xlsx',
                selected: _kind == 'xlsx',
                onTap: () => setState(() => _kind = 'xlsx'),
                color: DocumentSemanticColor.sheet,
              ),
              _TemplateKindChip(
                label: 'Slides',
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
            prefixIcon: const Icon(Icons.search),
          ),
          onChanged: (value) => setState(() => _query = value),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (recentTemplates.isNotEmpty) ...[
          Row(
            children: [
              Text(
                'Recently used',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const Spacer(),
              Text(
                '${recentTemplates.length}',
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 220,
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
        for (final category in categories)
          if (filtered.any((template) => template.category == category)) ...[
            Row(
              children: [
                Text(category, style: Theme.of(context).textTheme.titleLarge),
                const Spacer(),
                TextButton(
                  onPressed: () => setState(() {
                    _query = '';
                    _categoryView = category;
                  }),
                  child: Text(l10n.viewAll),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              height: 220,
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

class _RecentToolsCard extends StatelessWidget {
  const _RecentToolsCard({required this.onViewAll});

  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tools = [
      (
        Icons.document_scanner_outlined,
        l10n.scanDocument,
        DocumentSemanticColor.image,
      ),
      (Icons.picture_as_pdf_outlined, l10n.pdfTool, DocumentSemanticColor.pdf),
      (Icons.merge_type_outlined, l10n.mergePdf, DocumentSemanticColor.slide),
      (Icons.lock_outline, l10n.lockPdf, DocumentSemanticColor.sheet),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  l10n.recentTools,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Spacer(),
                TextButton(onPressed: onViewAll, child: Text(l10n.viewAll)),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                for (final tool in tools)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Column(
                        children: [
                          _ColoredIcon(
                            icon: tool.$1,
                            color: tool.$3.resolve(
                              Theme.of(context).colorScheme,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            tool.$2,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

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

class _FileListCard extends ConsumerWidget {
  const _FileListCard({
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
    final l10n = AppLocalizations.of(context);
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
        trailing: selecting
            ? Icon(selected ? Icons.check_circle : Icons.radio_button_unchecked)
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: l10n.favorite,
                    onPressed: onFavorite,
                    icon: Icon(
                      item.isFavorite ? Icons.star : Icons.star_border,
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.more,
                    onPressed: onMenu,
                    icon: const Icon(Icons.more_horiz),
                  ),
                ],
              ),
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
            title: const Text('iCloud / device files'),
            subtitle: Text(l10n.importFile),
            trailing: const Icon(Icons.chevron_right),
            onTap: onImport,
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.add_to_drive_outlined),
            title: const Text('Google Drive'),
            subtitle: const Text('Connect when OAuth is configured'),
            trailing: const Icon(Icons.add_circle_outline),
            onTap: () => _showConnectionState(context, 'Google Drive'),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.cloud_queue_outlined),
            title: const Text('Dropbox'),
            subtitle: const Text('Connect when OAuth is configured'),
            trailing: const Icon(Icons.add_circle_outline),
            onTap: () => _showConnectionState(context, 'Dropbox'),
          ),
        ],
      ),
    );
  }

  void _showConnectionState(BuildContext context, String provider) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$provider connection is not configured yet.')),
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
              tooltip: 'Favorite',
              onPressed: onFavorite,
              icon: Icon(item.isFavorite ? Icons.star : Icons.star_border),
            ),
            IconButton(
              tooltip: 'More',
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
                      tooltip: 'Favorite',
                      onPressed: onFavorite,
                      icon: Icon(
                        item.isFavorite ? Icons.star : Icons.star_border,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    IconButton(
                      tooltip: 'More',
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
  const _FileThumbnail({required this.item, this.large = false});

  final FileItem item;
  final bool large;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = large ? 72.0 : 48.0;
    final child = SizedBox(
      width: size,
      height: size,
      child: _buildThumbnail(context, ref),
    );
    return child;
  }

  Widget _buildThumbnail(BuildContext context, WidgetRef ref) {
    if (!ref.watch(showThumbnailsProvider)) {
      return _DocumentTypeIcon(item.type, size: large ? 42 : 30);
    }
    final location = item.location;
    if (item.type == DocumentFileType.image && location is SandboxLocation) {
      return ClipRRect(
        borderRadius: AppRadius.button,
        child: Image.file(
          File(location.path),
          width: double.infinity,
          height: double.infinity,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) =>
              _DocumentTypeIcon(item.type, size: large ? 42 : 30),
        ),
      );
    }
    return Center(child: _DocumentTypeIcon(item.type, size: large ? 42 : 30));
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
      width: 168,
      child: InkWell(
        borderRadius: AppRadius.card,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 165,
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: _TemplatePreviewPaper(template: template),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: Text(
                    template.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                _TemplateTypeBadge(type: template.type, compact: true),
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
            Row(
              children: [
                _ColoredIcon(
                  icon: _templateIcon(template.type),
                  color: color,
                  iconSize: 22,
                ),
                const Spacer(),
                Text(
                  template.extension.toUpperCase(),
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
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
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppRadius.button,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Icon(icon, color: color, size: iconSize),
      ),
    );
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
    final icon = switch (type) {
      DocumentFileType.docx => Icons.description_outlined,
      DocumentFileType.xlsx => Icons.table_chart_outlined,
      DocumentFileType.pptx => Icons.slideshow_outlined,
      DocumentFileType.pdf => Icons.picture_as_pdf_outlined,
      DocumentFileType.image => Icons.image_outlined,
      DocumentFileType.unknown => Icons.insert_drive_file_outlined,
    };
    return _ColoredIcon(
      icon: icon,
      color: semantic.resolve(Theme.of(context).colorScheme),
      iconSize: size,
    );
  }
}

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final themeMode = ref.watch(themeModeProvider);
    final locale = ref.watch(localeProvider);
    final showThumbnails = ref.watch(showThumbnailsProvider);
    final showExtensions = ref.watch(showExtensionsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const SizedBox.shrink(),
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        leading: BackButton(onPressed: () => context.go('/home')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text(
            l10n.settings,
            style: Theme.of(
              context,
            ).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(l10n.settingsMessage),
          const SizedBox(height: AppSpacing.lg),
          Text(l10n.language, style: Theme.of(context).textTheme.titleMedium),
          DropdownButton<Locale>(
            value: locale,
            isExpanded: true,
            items: const [
              DropdownMenuItem(value: Locale('en'), child: Text('English')),
              DropdownMenuItem(value: Locale('vi'), child: Text('Tiếng Việt')),
            ],
            onChanged: (value) {
              if (value != null) {
                ref.read(localeProvider.notifier).state = value;
                _persist(ref);
              }
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(l10n.theme, style: Theme.of(context).textTheme.titleMedium),
          SegmentedButton<ThemeMode>(
            segments: [
              ButtonSegment(
                value: ThemeMode.system,
                label: Text(l10n.systemTheme),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                label: Text(l10n.lightTheme),
              ),
              ButtonSegment(value: ThemeMode.dark, label: Text(l10n.darkTheme)),
            ],
            selected: {themeMode},
            onSelectionChanged: (value) => _updateTheme(ref, value.first),
          ),
          const SizedBox(height: AppSpacing.xl),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: Text(l10n.fileExtensions),
                  subtitle: Text(l10n.fileExtensionsDescription),
                  value: showExtensions,
                  onChanged: (value) => _updateExtensions(ref, value),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: Text(l10n.showThumbnails),
                  subtitle: Text(l10n.showThumbnailsDescription),
                  value: showThumbnails,
                  onChanged: (value) => _updateThumbnails(ref, value),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.star_outline),
                  title: Text(l10n.rateApp),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Thank you for using DocumentApp.'),
                    ),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.ios_share_outlined),
                  title: Text(l10n.shareApp),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Share sheet is available from a document.',
                      ),
                    ),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.help_outline),
                  title: Text(l10n.support),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      _showInfo(context, l10n.support, l10n.settingsMessage),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.shield_outlined),
                  title: Text(l10n.security),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      _showInfo(context, l10n.security, l10n.aboutPrivacy),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(l10n.terms),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      _showInfo(context, l10n.terms, l10n.aboutPrivacy),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.code_outlined),
                  title: Text(l10n.licenses),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: l10n.appName,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            '${l10n.version} 0.1.0\n${l10n.aboutPrivacy}',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  void _showInfo(BuildContext context, String title, String message) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context).close),
          ),
        ],
      ),
    );
  }

  void _updateTheme(WidgetRef ref, ThemeMode value) {
    ref.read(themeModeProvider.notifier).state = value;
    _persist(ref);
  }

  void _updateExtensions(WidgetRef ref, bool value) {
    ref.read(showExtensionsProvider.notifier).state = value;
    _persist(ref);
  }

  void _updateThumbnails(WidgetRef ref, bool value) {
    ref.read(showThumbnailsProvider.notifier).state = value;
    _persist(ref);
  }

  void _persist(WidgetRef ref) {
    final theme = switch (ref.read(themeModeProvider)) {
      ThemeMode.system => ThemePreference.system,
      ThemeMode.light => ThemePreference.light,
      ThemeMode.dark => ThemePreference.dark,
    };
    final snapshot = SettingsSnapshot(
      languageCode: ref.read(localeProvider).languageCode,
      theme: theme,
      showThumbnails: ref.read(showThumbnailsProvider),
      showExtensions: ref.read(showExtensionsProvider),
    );
    ref.read(settingsRepositoryProvider).save(snapshot);
  }
}

class ErrorPage extends StatelessWidget {
  const ErrorPage({required this.message, super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(body: Center(child: Text(message)));
  }
}

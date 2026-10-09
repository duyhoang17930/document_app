import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/engines/scan/engine_scan.dart';

import '../app.dart';
import '../l10n/app_localizations.dart';
import '../services/local_document_library.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<FileItem> _recent = const [];

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    await LocalDocumentLibrary.instance.initialize();
    final recent = await LocalDocumentLibrary.instance.repository.list();
    if (mounted) setState(() => _recent = recent.take(4).toList());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Text(l10n.welcome, style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: AppSpacing.sm),
        Text(l10n.welcomeMessage),
        const SizedBox(height: AppSpacing.lg),
        FilledButton.icon(
          onPressed: () => context.go('/files'),
          icon: const Icon(Icons.folder_open_outlined),
          label: Text(l10n.openFiles),
        ),
        const SizedBox(height: AppSpacing.xl),
        Text(
          l10n.recentDocuments,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.md),
        if (_recent.isEmpty)
          AppEmptyState(
            icon: Icons.description_outlined,
            title: l10n.recentDocuments,
            message: l10n.noRecentDocuments,
          )
        else
          ..._recent.map(
            (item) => Card(
              child: ListTile(
                leading: _DocumentTypeIcon(item.type),
                title: Text(item.name),
                subtitle: Text(_fileSize(item.sizeBytes)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/editor', extra: item),
              ),
            ),
          ),
      ],
    );
  }

  String _fileSize(int bytes) => '$bytes bytes';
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
    final items = await _repository.list(
      query: _query,
      favoritesOnly: _favoritesOnly,
    );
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
      await _reload();
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  Future<void> _toggleFavorite(FileItem item) async {
    await _repository.save(item.copyWith(isFavorite: !item.isFavorite));
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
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
            (item) => Card(
              child: ListTile(
                leading: _DocumentTypeIcon(item.type),
                title: Text(item.name),
                subtitle: Text('${item.sizeBytes} bytes'),
                onTap: () => context.push('/editor', extra: item),
                trailing: IconButton(
                  tooltip: l10n.favorite,
                  onPressed: () => _toggleFavorite(item),
                  icon: Icon(item.isFavorite ? Icons.star : Icons.star_border),
                ),
              ),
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
          final images = [
            for (final page in pages) await File(page.path).readAsBytes(),
          ];
          bytes = await const DefaultImageToPdfService().convert(images);
          name = 'Scan-${now.millisecondsSinceEpoch}.pdf';
        default:
          bytes = await const DefaultPdfExportService().createBlankDocument(
            title: 'DocumentApp PDF',
          );
          name = 'Document-${now.millisecondsSinceEpoch}.pdf';
      }
      final item = await service.importBytes(bytes: bytes, name: name);
      await library.repository.save(item);
      if (mounted) context.push('/editor', extra: item);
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

  Future<void> _printOrShare({required bool share}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await const DefaultPdfExportService().createBlankDocument(
        title: 'DocumentApp PDF',
      );
      if (share) {
        await Printing.sharePdf(bytes: bytes, filename: 'DocumentApp.pdf');
      } else {
        await Printing.layoutPdf(onLayout: (_) async => bytes);
      }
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tools = [
      _ToolSpec(
        Icons.document_scanner_outlined,
        l10n.scanDocument,
        'scan',
        DocumentSemanticColor.image,
      ),
      _ToolSpec(
        Icons.picture_as_pdf_outlined,
        l10n.pdfTool,
        'pdf',
        DocumentSemanticColor.pdf,
      ),
      _ToolSpec(
        Icons.print_outlined,
        l10n.printTool,
        'print',
        DocumentSemanticColor.sheet,
      ),
      _ToolSpec(
        Icons.ios_share_outlined,
        l10n.shareTool,
        'share',
        DocumentSemanticColor.slide,
      ),
    ];
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Text(l10n.tools, style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: AppSpacing.xs),
        Text(l10n.toolsMessage),
        const SizedBox(height: AppSpacing.lg),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 240,
            mainAxisExtent: 120,
            crossAxisSpacing: AppSpacing.md,
            mainAxisSpacing: AppSpacing.md,
          ),
          itemCount: tools.length,
          itemBuilder: (context, index) => Card(
            child: InkWell(
              borderRadius: AppRadius.card,
              onTap: () {
                final action = tools[index].action;
                if (action == 'print') {
                  _printOrShare(share: false);
                } else if (action == 'share') {
                  _printOrShare(share: true);
                } else {
                  _run(action);
                }
              },
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _ColoredIcon(
                      icon: tools[index].icon,
                      color: tools[index].color.resolve(
                        Theme.of(context).colorScheme,
                      ),
                    ),
                    Text(tools[index].label),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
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

  Future<void> _create(_TemplateSpec template) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final library = LocalDocumentLibrary.instance;
      final service = await library.initialize();
      if (service == null) throw StateError('Local storage is unavailable.');
      final item = await service.importBytes(
        bytes: template.bytes(),
        name: '${template.fileName}.${template.extension}',
      );
      await library.repository.save(item);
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
    final templates = [
      _TemplateSpec(
        Icons.description_outlined,
        l10n.blankDocument,
        'Blank',
        'docx',
        LocalDocumentFactory.docx,
        DocumentSemanticColor.word,
      ),
      _TemplateSpec(
        Icons.notes_outlined,
        l10n.meetingNotes,
        'Meeting notes',
        'docx',
        () => LocalDocumentFactory.docx(text: 'Meeting notes'),
        DocumentSemanticColor.word,
      ),
      _TemplateSpec(
        Icons.table_chart_outlined,
        l10n.budgetSheet,
        'Budget',
        'xlsx',
        LocalDocumentFactory.xlsx,
        DocumentSemanticColor.sheet,
      ),
      _TemplateSpec(
        Icons.slideshow_outlined,
        l10n.projectSlides,
        'Project',
        'pptx',
        LocalDocumentFactory.pptx,
        DocumentSemanticColor.slide,
      ),
    ];
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Text(l10n.templates, style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: AppSpacing.xs),
        Text(l10n.templatesMessage),
        const SizedBox(height: AppSpacing.lg),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 260,
            mainAxisExtent: 150,
            crossAxisSpacing: AppSpacing.md,
            mainAxisSpacing: AppSpacing.md,
          ),
          itemCount: templates.length,
          itemBuilder: (context, index) => Card(
            child: InkWell(
              borderRadius: AppRadius.card,
              onTap: () => _create(templates[index]),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _ColoredIcon(
                      icon: templates[index].icon,
                      color: templates[index].color.resolve(
                        Theme.of(context).colorScheme,
                      ),
                    ),
                    Text(templates[index].label),
                    Text(
                      templates[index].extension.toUpperCase(),
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ToolSpec {
  const _ToolSpec(this.icon, this.label, this.action, this.color);

  final IconData icon;
  final String label;
  final String action;
  final DocumentSemanticColor color;
}

class _TemplateSpec {
  const _TemplateSpec(
    this.icon,
    this.label,
    this.fileName,
    this.extension,
    this.bytes,
    this.color,
  );

  final IconData icon;
  final String label;
  final String fileName;
  final String extension;
  final List<int> Function() bytes;
  final DocumentSemanticColor color;
}

class _ColoredIcon extends StatelessWidget {
  const _ColoredIcon({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppRadius.button,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Icon(icon, color: color),
      ),
    );
  }
}

class _DocumentTypeIcon extends StatelessWidget {
  const _DocumentTypeIcon(this.type);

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
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settings),
        leading: BackButton(onPressed: () => context.go('/home')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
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
            onSelectionChanged: (value) =>
                ref.read(themeModeProvider.notifier).state = value.first,
          ),
          const SizedBox(height: AppSpacing.xl),
          Text(l10n.privacy, style: Theme.of(context).textTheme.titleMedium),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.showThumbnails),
            subtitle: Text(l10n.showThumbnailsDescription),
            value: showThumbnails,
            onChanged: (value) =>
                ref.read(showThumbnailsProvider.notifier).state = value,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: false,
            onChanged: null,
            title: Text(l10n.appLock),
            subtitle: Text(l10n.appLockDescription),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(l10n.aboutPrivacy),
        ],
      ),
    );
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

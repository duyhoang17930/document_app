import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';

import 'package:document_app_core/document_app_core.dart';
import 'package:document_app_design_system/design_system.dart';

import '../app.dart';
import '../l10n/app_localizations.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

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
        AppEmptyState(
          icon: Icons.description_outlined,
          title: l10n.recentDocuments,
          message: l10n.noRecentDocuments,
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
  final _repository = InMemoryFileRepository();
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
    final directory = await getApplicationDocumentsDirectory();
    if (!mounted) return;
    _fileService = SandboxFileService(
      root: Directory('${directory.path}${Platform.pathSeparator}documents'),
    );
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
                leading: Icon(
                  _iconFor(item.type),
                  color: _colorFor(context, item.type),
                ),
                title: Text(item.name),
                subtitle: Text('${item.sizeBytes} bytes'),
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

  IconData _iconFor(DocumentFileType type) => switch (type) {
    DocumentFileType.docx => Icons.description_outlined,
    DocumentFileType.xlsx => Icons.table_chart_outlined,
    DocumentFileType.pptx => Icons.slideshow_outlined,
    DocumentFileType.pdf => Icons.picture_as_pdf_outlined,
    DocumentFileType.image => Icons.image_outlined,
    DocumentFileType.unknown => Icons.insert_drive_file_outlined,
  };

  Color _colorFor(BuildContext context, DocumentFileType type) {
    final semantic = switch (type) {
      DocumentFileType.docx => DocumentSemanticColor.word,
      DocumentFileType.xlsx => DocumentSemanticColor.sheet,
      DocumentFileType.pptx => DocumentSemanticColor.slide,
      DocumentFileType.pdf => DocumentSemanticColor.pdf,
      DocumentFileType.image => DocumentSemanticColor.image,
      DocumentFileType.unknown => DocumentSemanticColor.unknown,
    };
    return semantic.resolve(Theme.of(context).colorScheme);
  }
}

class ToolsPage extends StatelessWidget {
  const ToolsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tools = [
      (Icons.document_scanner_outlined, l10n.scanDocument),
      (Icons.picture_as_pdf_outlined, l10n.pdfTool),
      (Icons.print_outlined, l10n.printTool),
      (Icons.ios_share_outlined, l10n.shareTool),
    ];
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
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
              onTap: () {},
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [Icon(tools[index].$1), Text(tools[index].$2)],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class TemplatesPage extends StatelessWidget {
  const TemplatesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final templates = [
      (Icons.description_outlined, l10n.blankDocument),
      (Icons.notes_outlined, l10n.meetingNotes),
      (Icons.table_chart_outlined, l10n.budgetSheet),
      (Icons.slideshow_outlined, l10n.projectSlides),
    ];
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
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
              onTap: () {},
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(templates[index].$1),
                    Text(templates[index].$2),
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

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final themeMode = ref.watch(themeModeProvider);
    final locale = ref.watch(localeProvider);
    final networkConversionConsent = ref.watch(
      networkConversionConsentProvider,
    );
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
            title: Text(l10n.networkConversion),
            subtitle: Text(l10n.networkConversionDescription),
            value: networkConversionConsent,
            onChanged: (value) =>
                ref.read(networkConversionConsentProvider.notifier).state =
                    value,
          ),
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

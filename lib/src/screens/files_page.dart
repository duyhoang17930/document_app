part of 'app_pages.dart';

class FilesPage extends StatefulWidget {
  const FilesPage({super.key});

  @override
  State<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<FilesPage> {
  final _repository = LocalDocumentLibrary.instance.repository;
  final _scrollController = ScrollController();
  final _scrollRegistration = TabScrollRegistration(1);
  SandboxFileService? _fileService;
  bool _isImporting = false;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  @override
  void dispose() {
    _scrollRegistration.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    final service = await LocalDocumentLibrary.instance.initializeForDisplay();
    if (!mounted) return;
    _fileService = service;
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
      if (mounted) context.go('/home');
    } catch (_) {
      if (mounted) {
        AppAnnouncementBar.show(
          context,
          message: AppLocalizations.of(context).importFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    _scrollRegistration.update(context, _scrollController);
    final l10n = AppLocalizations.of(context);
    return ListView(
      key: const PageStorageKey<String>('files-root-scroll'),
      controller: _scrollController,
      padding: EdgeInsets.only(
        // AppShell extends the body behind the 78px floating glass nav.
        bottom: 96,
      ),
      children: [
        _FilesPageHeader(title: l10n.files),
        const SizedBox(height: 12),
        _StorageProvidersCard(onImport: _importFile),
      ],
    );
  }
}

class _FilesPageHeader extends StatelessWidget {
  const _FilesPageHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 112,
      child: Stack(
        children: [
          Positioned(
            top: 22,
            right: 8,
            child: _PageSettingsButton(
              label: AppLocalizations.of(context).settings,
              onPressed: () => context.push('/settings'),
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
        ],
      ),
    );
  }
}

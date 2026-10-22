part of 'app_pages.dart';

class FilesPage extends StatefulWidget {
  const FilesPage({super.key});

  @override
  State<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<FilesPage> {
  final _repository = LocalDocumentLibrary.instance.repository;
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).importFailed)),
        );
      }
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListView(
      padding: EdgeInsets.only(
        bottom: 20 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      children: [
        _FilesPageHeader(title: l10n.files),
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
      height: 90,
      child: Stack(
        children: [
          Positioned(
            top: 34,
            right: 20,
            child: Tooltip(
              message: AppLocalizations.of(context).settings,
              child: Semantics(
                button: true,
                label: AppLocalizations.of(context).settings,
                child: InkWell(
                  onTap: () => context.go('/settings'),
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: AppIconifyMaterial(
                      AppIcons.settings,
                      assetPath: 'assets/icons/home/settings-gear.svg',
                      size: 24,
                      assetColor: scheme.onSurface,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Align(
              alignment: const Alignment(0, 0.18),
              child: Text(
                title,
                style: TextStyle(
                  fontFamily: AppTypography.displayFamily,
                  fontFamilyFallback: AppTypography.fallbackFamilies,
                  color: scheme.onSurface,
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  height: 1.15,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

part of 'app_pages.dart';

class LibraryPickerArgs {
  const LibraryPickerArgs({
    this.types = const {
      DocumentFileType.docx,
      DocumentFileType.xlsx,
      DocumentFileType.pptx,
      DocumentFileType.pdf,
      DocumentFileType.image,
    },
  });
  final Set<DocumentFileType> types;
}

class LibraryPickerPage extends StatefulWidget {
  const LibraryPickerPage({this.args = const LibraryPickerArgs(), super.key});
  final LibraryPickerArgs args;
  @override
  State<LibraryPickerPage> createState() => _LibraryPickerPageState();
}

class _LibraryPickerPageState extends State<LibraryPickerPage> {
  List<FileItem> _files = [];
  FileItem? _selectedFile;
  String _query = '';
  bool _byName = false;
  UiLoadStatus _status = UiLoadStatus.loading;
  @override
  void initState() {
    super.initState();
    LocalDocumentLibrary.instance.addListener(_onLibraryChanged);
    _load();
  }

  void _onLibraryChanged() {
    if (mounted) unawaited(_load());
  }

  @override
  void dispose() {
    LocalDocumentLibrary.instance.removeListener(_onLibraryChanged);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();
      final files = await library.repository.list();
      if (mounted) {
        setState(() {
          _files = files
              .where((f) => widget.args.types.contains(f.type))
              .toList();
          _selectedFile = null;
          _status = UiLoadStatus.ready;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _status = UiLoadStatus.error);
        AppAnnouncementBar.show(
          context,
          message: AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    }
  }

  Future<void> _import() async {
    try {
      final files = await const ToolFilePicker().pickFromDevice(
        ToolFilePickerSpec(types: widget.args.types),
      );
      if (mounted && files.isNotEmpty) context.pop(files.single);
    } catch (_) {
      if (mounted) {
        setState(() => _status = UiLoadStatus.permission);
        AppAnnouncementBar.show(
          context,
          message: AppLocalizations.of(context).importFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final files =
        _files
            .where((f) => f.name.toLowerCase().contains(_query.toLowerCase()))
            .toList()
          ..sort(
            (a, b) => _byName
                ? a.name.toLowerCase().compareTo(b.name.toLowerCase())
                : b.modifiedAt.compareTo(a.modifiedAt),
          );
    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            _LibraryPickerHeader(
              title: l.chooseFile,
              onClose: () => context.pop(),
              compact: true,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                children: [
                  _LibraryPickerSearch(
                    hintText: l.search,
                    onChanged: (v) => setState(() => _query = v),
                    compact: true,
                  ),
                  const SizedBox(height: 14),
                  _LibraryPickerImportCard(
                    title: _deviceImportTitle(context),
                    subtitle: _deviceImportSubtitle(context),
                    onTap: _import,
                    compact: true,
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _fromAppLabel(context),
                          style: TextStyle(
                            fontFamily: AppTypography.displayFamily,
                            fontFamilyFallback: AppTypography.fallbackFamilies,
                            color: scheme.onSurface,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        _fileCountLabel(context, files.length),
                        style: TextStyle(
                          fontFamily: AppTypography.textFamily,
                          fontFamilyFallback: AppTypography.fallbackFamilies,
                          color: scheme.onSurface,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: _byName ? l.recent : l.nameLabel,
                        onPressed: () => setState(() => _byName = !_byName),
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.sort_rounded,
                          size: 21,
                          color: scheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (_status != UiLoadStatus.ready)
                    AppStatusView(
                      status: _status,
                      title: _status == UiLoadStatus.loading
                          ? l.loading
                          : l.permissionTitle,
                      message: _status == UiLoadStatus.loading
                          ? l.loading
                          : l.permissionMessage,
                      action: TextButton(
                        onPressed: _load,
                        child: Text(l.retry),
                      ),
                    )
                  else if (files.isEmpty)
                    AppEmptyState(
                      icon: Icons.folder_open,
                      title: l.files,
                      message: l.noFiles,
                    )
                  else
                    for (final item in files)
                      _LibraryPickerFileRow(
                        item: item,
                        selected: _selectedFile?.id == item.id,
                        onTap: () => setState(() {
                          _selectedFile = _selectedFile?.id == item.id
                              ? null
                              : item;
                        }),
                        compact: true,
                      ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _selectedFile == null
                      ? null
                      : () => context.pop(_selectedFile),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.blue,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppRadius.button,
                    ),
                    textStyle: AppTypography.textSemibold,
                    disabledBackgroundColor: scheme.surfaceContainerHighest,
                    disabledForegroundColor: scheme.onSurfaceVariant,
                  ),
                  icon: const AppIconifyMaterial(
                    Icons.arrow_forward_rounded,
                    size: 18,
                    color: Colors.white,
                  ),
                  label: Text(l.uiContinue),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _fromAppLabel(BuildContext context) =>
      Localizations.localeOf(context).languageCode == 'vi'
      ? 'Từ ứng dụng này'
      : 'From this app';

  String _fileCountLabel(BuildContext context, int count) {
    if (Localizations.localeOf(context).languageCode == 'vi') {
      return '$count tệp';
    }
    return '$count ${count == 1 ? 'file' : 'files'}';
  }
}

class _LibraryPickerHeader extends StatelessWidget {
  const _LibraryPickerHeader({
    required this.title,
    required this.onClose,
    this.compact = false,
  });

  final String title;
  final VoidCallback onClose;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: compact ? 52 : 64,
      color: scheme.surface,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              onPressed: onClose,
              icon: const AppIconifyMaterial(Icons.close),
              iconSize: compact ? 22 : 25,
              color: scheme.onSurface,
            ),
          ),
          Text(
            title,
            style: TextStyle(
              fontFamily: AppTypography.displayFamily,
              fontFamilyFallback: AppTypography.fallbackFamilies,
              color: scheme.onSurface,
              fontSize: compact ? 18 : 20,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _LibraryPickerSearch extends StatelessWidget {
  const _LibraryPickerSearch({
    required this.hintText,
    required this.onChanged,
    this.compact = false,
  });

  final String hintText;
  final ValueChanged<String> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return AppSearchField(
      hintText: hintText,
      onChanged: onChanged,
      compact: compact,
      fontSize: compact ? 14 : 16,
    );
  }
}

class _LibraryPickerImportCard extends StatelessWidget {
  const _LibraryPickerImportCard({
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.compact = false,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(compact ? 16 : 20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(compact ? 16 : 20),
        child: SizedBox(
          height: compact ? 62 : 72,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                const _DeviceImportIcon(),
                SizedBox(width: compact ? 12 : 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontFamily: AppTypography.textFamily,
                          fontFamilyFallback: AppTypography.fallbackFamilies,
                          color: scheme.onSurface,
                          fontSize: compact ? 16 : 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontFamily: AppTypography.textFamily,
                          fontFamilyFallback: AppTypography.fallbackFamilies,
                          color: scheme.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                AppIconifyMaterial(
                  Icons.chevron_right,
                  size: 20,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LibraryPickerFileRow extends StatelessWidget {
  const _LibraryPickerFileRow({
    required this.item,
    required this.selected,
    required this.onTap,
    this.compact = false,
  });

  final FileItem item;
  final bool selected;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: item.name,
      child: AnimatedContainer(
        duration: AppMotion.resolve(context, AppMotion.press),
        margin: const EdgeInsets.only(bottom: 2),
        decoration: BoxDecoration(
          color: selected ? scheme.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(11),
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: compact ? 8 : 12,
                horizontal: compact ? 8 : 0,
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: compact ? 48 : 72,
                    height: compact ? 60 : 88,
                    child: _FileThumbnail(
                      item: item,
                      large: !compact,
                      compactPage: true,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.textFamily,
                            fontFamilyFallback: AppTypography.fallbackFamilies,
                            color: scheme.onSurface,
                            fontSize: compact ? 16 : 17,
                            fontWeight: FontWeight.w400,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _homeFileMetadata(context, item),
                          style: TextStyle(
                            fontFamily: AppTypography.textFamily,
                            fontFamilyFallback: AppTypography.fallbackFamilies,
                            color: scheme.onSurfaceVariant,
                            fontSize: compact ? 13 : 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

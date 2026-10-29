part of 'app_pages.dart';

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
    final scheme = Theme.of(context).colorScheme;
    final types = <(DocumentFileType, String, String)>[
      (DocumentFileType.docx, l10n.doc, 'W'),
      (DocumentFileType.xlsx, l10n.sheet, 'X'),
      (DocumentFileType.pptx, l10n.slide, 'P'),
      (DocumentFileType.pdf, l10n.pdfTool, 'PDF'),
    ];
    return SafeArea(
      top: false,
      child: Material(
        color: scheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 52,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.filter,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppTypography.displayFamily,
                  fontFamilyFallback: AppTypography.fallbackFamilies,
                  color: scheme.onSurface,
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                l10n.modeFormat,
                style: TextStyle(
                  fontFamily: AppTypography.textFamily,
                  fontFamilyFallback: AppTypography.fallbackFamilies,
                  color: scheme.onSurface,
                  fontSize: 16,
                  fontWeight: FontWeight.w400,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 10),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 12,
                  mainAxisExtent: 58,
                ),
                itemCount: types.length,
                itemBuilder: (context, index) {
                  final type = types[index];
                  return _FilterTypeCard(
                    type: type.$1,
                    label: type.$2,
                    letter: type.$3,
                    selected: _selected == type.$1,
                    onTap: () => setState(() => _selected = type.$1),
                  );
                },
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: _selected == null
                          ? null
                          : () => setState(() => _selected = null),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        backgroundColor: scheme.surfaceContainerHighest,
                        disabledBackgroundColor: scheme.surfaceContainerHighest,
                        foregroundColor: scheme.onSurfaceVariant,
                        disabledForegroundColor: scheme.onSurfaceVariant,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontFamily: AppTypography.textFamily,
                          fontFamilyFallback: AppTypography.fallbackFamilies,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: Text(l10n.reset),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () =>
                          Navigator.pop(context, _FilterResult(_selected)),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        backgroundColor: const Color(0xFF2588F8),
                        foregroundColor: scheme.onPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontFamily: AppTypography.textFamily,
                          fontFamilyFallback: AppTypography.fallbackFamilies,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: Text(l10n.ok),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterTypeCard extends StatelessWidget {
  const _FilterTypeCard({
    required this.type,
    required this.label,
    required this.letter,
    required this.selected,
    required this.onTap,
  });

  final DocumentFileType type;
  final String label;
  final String letter;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = switch (type) {
      DocumentFileType.docx => const Color(0xFF2F6EDB),
      DocumentFileType.xlsx => const Color(0xFF16B364),
      DocumentFileType.pptx => const Color(0xFFFF6B22),
      DocumentFileType.pdf => const Color(0xFFEF4652),
      _ => const Color(0xFF2588F8),
    };
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: AppPressable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: AppMotion.resolve(
            context,
            const Duration(milliseconds: 160),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: selected ? scheme.primaryContainer : scheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? scheme.primary : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Row(
            children: [
              _FilterTypeIcon(type: type, letter: letter, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.textFamily,
                    fontFamilyFallback: AppTypography.fallbackFamilies,
                    color: scheme.onSurface,
                    fontSize: 16,
                    fontWeight: FontWeight.w400,
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterTypeIcon extends StatelessWidget {
  const _FilterTypeIcon({
    required this.type,
    required this.letter,
    required this.color,
  });

  final DocumentFileType type;
  final String letter;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: type == DocumentFileType.pdf
          ? const AppIconifyMaterial(
              Icons.picture_as_pdf_rounded,
              size: 21,
              color: Colors.white,
            )
          : Text(
              letter,
              style: const TextStyle(
                fontFamily: AppTypography.displayFamily,
                fontFamilyFallback: AppTypography.fallbackFamilies,
                color: Colors.white,
                fontSize: 21,
                fontWeight: FontWeight.w700,
                height: 1,
              ),
            ),
    );
  }
}

class _PageSettingsButton extends StatelessWidget {
  const _PageSettingsButton({required this.onPressed, required this.label});

  final VoidCallback onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    return Semantics(
      button: true,
      label: label,
      child: IconButton(
        onPressed: onPressed,
        tooltip: label,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 44, height: 44),
        splashRadius: 22,
        icon: AppIconifyMaterial(
          AppIcons.settings,
          assetPath: 'assets/icons/home/settings-gear.svg',
          size: 20,
          assetColor: color,
          color: color,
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
    final scheme = Theme.of(context).colorScheme;
    return AppLowerPerimeterBorder(
      color: OfficeAppColors.of(context).accentBorder,
      radius: 19,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(19),
        ),
        child: Column(
          children: [
            _FilesProviderRow(
              icon: const _DeviceImportIcon(),
              title: _deviceImportTitle(context),
              subtitle: _deviceImportSubtitle(context),
              trailing: Icons.chevron_right_rounded,
              onTap: onImport,
            ),
            const _FilesProviderDivider(),
            _FilesProviderRow(
              icon: const _GoogleDriveIcon(),
              title: l10n.addFromGoogleDrive,
              subtitle: l10n.browseGoogleDriveFiles,
              trailing: Icons.add_rounded,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      const CloudFilesPage(provider: CloudProvider.googleDrive),
                ),
              ),
            ),
            const _FilesProviderDivider(),
            _FilesProviderRow(
              icon: const _DropboxIcon(),
              title: l10n.addFromDropbox,
              subtitle: l10n.browseDropboxFiles,
              trailing: Icons.add_rounded,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      const CloudFilesPage(provider: CloudProvider.dropbox),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilesProviderRow extends StatelessWidget {
  const _FilesProviderRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.onTap,
  });

  final Widget icon;
  final String title;
  final String subtitle;
  final IconData trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppPressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(19),
      child: SizedBox(
        height: 68,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              SizedBox(width: 40, child: Center(child: icon)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 20,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.textFamily,
                            fontFamilyFallback: AppTypography.fallbackFamilies,
                            color: scheme.onSurface,
                            fontSize: 16,
                            fontWeight: FontWeight.w400,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    SizedBox(
                      height: 17,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.textFamily,
                            fontFamilyFallback: AppTypography.fallbackFamilies,
                            color: scheme.onSurfaceVariant,
                            fontSize: 13,
                            fontWeight: FontWeight.w400,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              AppIconifyMaterial(
                trailing,
                size: 21,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilesProviderDivider extends StatelessWidget {
  const _FilesProviderDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: 64, right: 18),
      child: Divider(height: 1, thickness: 1),
    );
  }
}

bool _usesICloudPicker(BuildContext context) =>
    !kIsWeb && Theme.of(context).platform == TargetPlatform.iOS;

String _deviceImportTitle(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  return _usesICloudPicker(context)
      ? l10n.uiAddFromDeviceOrICloud
      : l10n.addFromDevice;
}

String _deviceImportSubtitle(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  return _usesICloudPicker(context)
      ? l10n.browseDeviceOrICloudFiles
      : l10n.browseDeviceFiles;
}

class _DeviceImportIcon extends StatelessWidget {
  const _DeviceImportIcon();

  @override
  Widget build(BuildContext context) => AppIconifyMaterial(
    _usesICloudPicker(context) ? Icons.cloud_outlined : Icons.folder_rounded,
    size: 34,
    color: Color(0xFF168BEE),
  );
}

class _GoogleDriveIcon extends StatelessWidget {
  const _GoogleDriveIcon();

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size(34, 34), painter: _GoogleDrivePainter());
}

class _GoogleDrivePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 39;
    canvas.save();
    canvas.scale(scale);
    final green = Paint()..color = const Color(0xFF0F9D58);
    final yellow = Paint()..color = const Color(0xFFF4B400);
    final blue = Paint()..color = const Color(0xFF4285F4);
    final top = Path()
      ..moveTo(15, 3)
      ..lineTo(24, 3)
      ..lineTo(37, 26)
      ..lineTo(28, 26)
      ..close();
    final left = Path()
      ..moveTo(15, 3)
      ..lineTo(2, 26)
      ..lineTo(11, 26)
      ..lineTo(24, 3)
      ..close();
    final base = Path()
      ..moveTo(2, 26)
      ..lineTo(11, 26)
      ..lineTo(28, 26)
      ..lineTo(37, 26)
      ..lineTo(32, 35)
      ..lineTo(7, 35)
      ..close();
    canvas.drawPath(left, green);
    canvas.drawPath(top, yellow);
    canvas.drawPath(base, blue);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _DropboxIcon extends StatelessWidget {
  const _DropboxIcon();

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size(34, 34), painter: _DropboxPainter());
}

class _DropboxPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFF1675E8);
    final diamond = Path();
    void drawDiamond(double x, double y) {
      diamond
        ..reset()
        ..moveTo(x + 8, y)
        ..lineTo(x + 16, y + 5)
        ..lineTo(x + 8, y + 10)
        ..lineTo(x, y + 5)
        ..close();
      canvas.drawPath(diamond, paint);
    }

    drawDiamond(2, 7);
    drawDiamond(18, 7);
    drawDiamond(2, 18);
    drawDiamond(18, 18);
    final base = Path()
      ..moveTo(10, 29)
      ..lineTo(20, 34)
      ..lineTo(30, 29)
      ..lineTo(27, 27)
      ..lineTo(20, 31)
      ..lineTo(13, 27)
      ..close();
    canvas.drawPath(base, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _FileGridCard extends ConsumerWidget {
  const _FileGridCard({
    required this.item,
    required this.selected,
    required this.selecting,
    required this.onTap,
    required this.onMenu,
  });

  final FileItem item;
  final bool selected;
  final bool selecting;
  final VoidCallback onTap;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showExtensions = ref.watch(showExtensionsProvider);
    final scheme = Theme.of(context).colorScheme;
    final dateText = _homeFileAge(
      item.lastOpenedAt ?? item.modifiedAt,
      Localizations.localeOf(context).languageCode == 'vi',
    );
    return AppPressable(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selecting && selected
              ? scheme.primaryContainer.withValues(alpha: .55)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: _FileThumbnail(
                    item: item,
                    large: true,
                    compactPage: true,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 29),
                child: Text(
                  _displayName(item, showExtensions),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    height: 1.15,
                  ),
                ),
              ),
              const SizedBox(height: 1),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 12),
                child: Text(
                  dateText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppTypography.textFamily,
                    fontFamilyFallback: AppTypography.fallbackFamilies,
                    color: scheme.onSurfaceVariant.withValues(alpha: .72),
                    fontSize: 9.5,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
              const SizedBox(height: 1),
              if (selecting)
                Align(
                  alignment: Alignment.center,
                  child: AppIconifyMaterial(
                    selected
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 17,
                    color: selected ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                )
              else
                Align(
                  alignment: Alignment.center,
                  child: IconButton(
                    tooltip: AppLocalizations.of(context).more,
                    onPressed: onMenu,
                    constraints: const BoxConstraints.tightFor(
                      width: 40,
                      height: 26,
                    ),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    icon: AppIconifyMaterial(
                      Icons.more_horiz,
                      size: 17,
                      color: scheme.onSurfaceVariant.withValues(alpha: .72),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileThumbnail extends ConsumerWidget {
  const _FileThumbnail({
    required this.item,
    this.large = false,
    this.compactPage = false,
  });

  final FileItem item;
  final bool large;
  final bool compactPage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = large ? 70.0 : 48.0;
    final child = SizedBox(
      width: compactPage ? (large ? 70 : 35) : size,
      height: compactPage ? (large ? 94 : 46) : (large ? 94 : size),
      child: _buildThumbnail(context, ref),
    );
    return ClipRRect(borderRadius: AppRadius.thumbnail, child: child);
  }

  Widget _buildThumbnail(BuildContext context, WidgetRef ref) {
    final fallback = _filePlaceholder(context);
    if (!ref.watch(showThumbnailsProvider)) {
      return KeyedSubtree(
        key: ValueKey('thumbnail-icon-${item.id}'),
        child: fallback,
      );
    }
    final location = item.location;
    if (location is SandboxLocation &&
        {
          DocumentFileType.image,
          DocumentFileType.pdf,
          DocumentFileType.docx,
          DocumentFileType.xlsx,
          DocumentFileType.pptx,
        }.contains(item.type)) {
      return _ThumbnailPreview(item: item, fallback: fallback);
    }
    return KeyedSubtree(
      key: ValueKey('thumbnail-icon-${item.id}'),
      child: Center(child: fallback),
    );
  }

  Widget _filePlaceholder(BuildContext context) {
    final typeIcon = FittedBox(
      fit: BoxFit.scaleDown,
      child: _DocumentTypeIcon(item.type, size: large ? 34 : 30),
    );
    final layout = large ? 'grid' : 'list';
    final format = switch (item.type) {
      DocumentFileType.pdf => 'pdf',
      DocumentFileType.docx => 'word',
      DocumentFileType.xlsx => 'excel',
      DocumentFileType.pptx => 'pptx',
      _ => null,
    };
    if (format == null) {
      return FileTypeArtwork(type: item.type);
    }

    return Image.asset(
      'assets/images/file_placeholders/${layout}_$format.png',
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) => Center(child: typeIcon),
    );
  }
}

class _ThumbnailPreview extends StatefulWidget {
  const _ThumbnailPreview({required this.item, required this.fallback});

  final FileItem item;
  final Widget fallback;

  @override
  State<_ThumbnailPreview> createState() => _ThumbnailPreviewState();
}

class _ThumbnailPreviewState extends State<_ThumbnailPreview> {
  static const _renderTimeout = Duration(seconds: 12);
  late Future<Uint8List?> _future;
  late String _requestKey;
  bool _timedOut = false;

  @override
  void initState() {
    super.initState();
    _watch(widget.item);
  }

  @override
  void didUpdateWidget(covariant _ThumbnailPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_keyFor(oldWidget.item) != _keyFor(widget.item)) {
      _watch(widget.item);
    }
  }

  String _keyFor(FileItem item) {
    return '${item.id}:${item.sizeBytes}:${item.modifiedAt.microsecondsSinceEpoch}';
  }

  void _watch(FileItem item) {
    final key = _keyFor(item);
    _requestKey = key;
    _timedOut = false;
    final source = DocumentThumbnailService.instance.load(item);
    _future = source.timeout(
      _renderTimeout,
      onTimeout: () {
        if (mounted && _requestKey == key) {
          setState(() => _timedOut = true);
        }
        return null;
      },
    );
    unawaited(
      source.then<void>(
        (bytes) {
          if (mounted && _timedOut && _requestKey == key) {
            setState(() {
              _future = Future<Uint8List?>.value(bytes);
            });
          }
        },
        onError: (Object _) {
          if (mounted && _timedOut && _requestKey == key) {
            setState(() {
              _future = Future<Uint8List?>.value();
            });
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    key: ValueKey('thumbnail-request-$_requestKey'),
    future: _future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return _loadingPlaceholder(context, widget.item.id);
      }
      final bytes = snapshot.data;
      if (snapshot.hasError || bytes == null) {
        return KeyedSubtree(
          key: ValueKey('thumbnail-fallback-${widget.item.id}'),
          child: widget.fallback,
        );
      }
      return Image.memory(
        bytes,
        key: ValueKey('thumbnail-image-${widget.item.id}'),
        cacheWidth: 288,
        cacheHeight: 288,
        fit: BoxFit.contain,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (frame == null && !wasSynchronouslyLoaded) {
            return _loadingPlaceholder(context, widget.item.id);
          }
          return KeyedSubtree(
            key: ValueKey('thumbnail-rendered-${widget.item.id}'),
            child: child,
          );
        },
        errorBuilder: (context, error, stackTrace) => KeyedSubtree(
          key: ValueKey('thumbnail-fallback-${widget.item.id}'),
          child: widget.fallback,
        ),
      );
    },
  );

  Widget _loadingPlaceholder(BuildContext context, String fileId) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      key: ValueKey('thumbnail-loading-$fileId'),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: .24),
        borderRadius: AppRadius.thumbnail,
      ),
      child: Center(
        child: SizedBox.square(
          dimension: 14,
          child: CircularProgressIndicator(
            strokeWidth: 1.8,
            color: scheme.primary,
          ),
        ),
      ),
    );
  }
}

String _displayName(FileItem item, bool showExtensions) {
  if (showExtensions) return item.name;
  final dot = item.name.lastIndexOf('.');
  return dot > 0 ? item.name.substring(0, dot) : item.name;
}

String _homeFileMetadata(BuildContext context, FileItem item) {
  final isVietnamese = Localizations.localeOf(context).languageCode == 'vi';
  return '${_homeFileAge(item.lastOpenedAt ?? item.modifiedAt, isVietnamese)} · '
      '${_homeFileSize(item.sizeBytes)}';
}

String _homeFileAge(DateTime modifiedAt, bool isVietnamese) {
  final age = DateTime.now().difference(modifiedAt);
  if (age.isNegative || age.inMinutes < 1) {
    return isVietnamese ? 'Vừa xong' : 'Just now';
  }
  if (age.inHours < 1) {
    final minutes = age.inMinutes;
    return isVietnamese ? '$minutes phút trước' : '$minutes min ago';
  }
  if (age.inDays < 1) {
    final hours = age.inHours;
    return isVietnamese ? '$hours giờ trước' : '$hours hr ago';
  }
  if (age.inDays < 30) {
    final days = age.inDays;
    return isVietnamese ? '$days ngày trước' : '$days d ago';
  }
  final months = age.inDays ~/ 30;
  return isVietnamese ? '$months tháng trước' : '$months mo ago';
}

String _homeFileSize(int bytes) {
  if (bytes < 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  final kilobytes = bytes / 1024;
  if (kilobytes < 1024) return _compactFileNumber(kilobytes, 'KB');
  final megabytes = kilobytes / 1024;
  if (megabytes < 1024) return _compactFileNumber(megabytes, 'MB');
  return _compactFileNumber(megabytes / 1024, 'GB');
}

String _compactFileNumber(double value, String unit) {
  final number = value >= 10
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
  return '$number $unit';
}

class _ToolSpec {
  const _ToolSpec(this.icon, this.label, this.action, this.color, this.group);

  final IconData icon;
  final String label;
  final String action;
  final DocumentSemanticColor color;
  final String group;
}

String? _wordOfficeToolAsset(String action) => switch (action) {
  'annotate' => 'assets/icons/word_office_transparent/annotate.png',
  'compress' => 'assets/icons/word_office_transparent/compress.png',
  'excelToPdf' => 'assets/icons/word_office_transparent/excel_to_pdf.png',
  'imageToPdf' => 'assets/icons/word_office_transparent/images_to_pdf.png',
  'lock' => 'assets/icons/word_office_transparent/lock_pdf.png',
  'merge' => 'assets/icons/word_office_transparent/merge_pdf.png',
  'ocr' => 'assets/icons/word_office_transparent/ocr.png',
  'pdfToImage' => 'assets/icons/word_office_transparent/pdf_to_image.png',
  'pdfToWord' => 'assets/icons/word_office_transparent/pdf_to_word.png',
  'pptToPdf' => 'assets/icons/word_office_transparent/ppt_to_pdf.png',
  'print' => 'assets/icons/word_office_transparent/print.png',
  'scan' => 'assets/icons/word_office_transparent/scan_document.png',
  'share' => 'assets/icons/word_office_transparent/share.png',
  'sign' => 'assets/icons/word_office_transparent/sign.png',
  'split' => 'assets/icons/word_office_transparent/split_pdf.png',
  'unlock' => 'assets/icons/word_office_transparent/unlock_pdf.png',
  'wordToPdf' => 'assets/icons/word_office_transparent/word_to_pdf.png',
  _ => null,
};

class _WordOfficeToolIcon extends StatelessWidget {
  const _WordOfficeToolIcon({required this.tool, this.size = 32});

  final _ToolSpec tool;
  final double size;

  @override
  Widget build(BuildContext context) {
    final asset = _wordOfficeToolAsset(tool.action);
    if (asset == null) {
      return AppIconifyMaterial(
        AppIcons.tool(tool.action, tool.icon),
        size: size,
        color: tool.color.resolve(Theme.of(context).colorScheme),
      );
    }
    return Image.asset(
      asset,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      semanticLabel: tool.label,
    );
  }
}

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
              icon: const _ICloudFolderIcon(),
              title: l10n.addFromICloud,
              subtitle: l10n.browseICloudFiles,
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

class _ICloudFolderIcon extends StatelessWidget {
  const _ICloudFolderIcon();

  @override
  Widget build(BuildContext context) => const AppIconifyMaterial(
    Icons.folder_rounded,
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
      height: compactPage ? (large ? 94 : 52) : (large ? 94 : size),
      child: _buildThumbnail(context, ref),
    );
    return ClipRRect(borderRadius: AppRadius.thumbnail, child: child);
  }

  Widget _buildThumbnail(BuildContext context, WidgetRef ref) {
    final fallback = _filePlaceholder(context);
    final fit = compactPage && !large ? BoxFit.cover : BoxFit.contain;
    if (!ref.watch(showThumbnailsProvider)) {
      return fallback;
    }
    final location = item.location;
    if (item.type == DocumentFileType.image && location is SandboxLocation) {
      return ClipRRect(
        borderRadius: AppRadius.thumbnail,
        child: Image.file(
          File(location.path),
          width: double.infinity,
          height: double.infinity,
          fit: fit,
          errorBuilder: (context, error, stackTrace) => fallback,
        ),
      );
    }
    if (location is SandboxLocation &&
        {
          DocumentFileType.pdf,
          DocumentFileType.docx,
          DocumentFileType.xlsx,
          DocumentFileType.pptx,
        }.contains(item.type)) {
      return FutureBuilder<Uint8List?>(
        future: DocumentThumbnailService.instance.load(item),
        builder: (context, snapshot) => snapshot.data == null
            ? fallback
            : Image.memory(
                snapshot.data!,
                fit: fit,
                errorBuilder: (context, error, stackTrace) => fallback,
              ),
      );
    }
    return Center(child: fallback);
  }

  Widget _filePlaceholder(BuildContext context) {
    final layout = large ? 'grid' : 'list';
    final format = switch (item.type) {
      DocumentFileType.pdf => 'pdf',
      DocumentFileType.docx => 'word',
      DocumentFileType.xlsx => 'excel',
      DocumentFileType.pptx => 'pptx',
      _ => null,
    };
    if (format == null) {
      return Center(child: _DocumentTypeIcon(item.type, size: large ? 34 : 30));
    }

    return Image.asset(
      'assets/images/file_placeholders/${layout}_$format.png',
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) =>
          _DocumentTypeIcon(item.type, size: large ? 34 : 30),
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
    final letter = switch (kind) {
      'docx' => 'W',
      'xlsx' => 'X',
      _ => 'P',
    };
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: Colors.transparent,
        borderRadius: AppRadius.pill,
        child: AnimatedContainer(
          duration: AppMotion.resolve(
            context,
            const Duration(milliseconds: 180),
          ),
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFFD9E9FF)
                : Theme.of(context).colorScheme.surfaceContainerLowest,
            borderRadius: AppRadius.pill,
          ),
          child: AppPressable(
            onTap: onTap,
            borderRadius: AppRadius.pill,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: resolved,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Center(
                        child: Text(
                          letter,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    label,
                    style: TextStyle(
                      color: selected
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.onSurface,
                      fontSize: 15,
                      fontWeight: FontWeight.w400,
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

class _TemplateCard extends StatelessWidget {
  const _TemplateCard({
    required this.template,
    required this.onTap,
    this.showFileName = false,
  });

  final LocalTemplateDefinition template;
  final VoidCallback onTap;
  final bool showFileName;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 116,
      child: AppPressable(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final titleFontSize =
                14 * MediaQuery.textScalerOf(context).scale(1);
            final titleHeight = titleFontSize * 1.25 * 2;
            final previewHeight = constraints.maxHeight.isFinite
                ? (constraints.maxHeight - 12 - titleHeight)
                      .clamp(48.0, 160.0)
                      .toDouble()
                : 160.0;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  height: previewHeight,
                  child: _TemplatePreviewPaper(template: template),
                ),
                const SizedBox(height: 10),
                Text(
                  showFileName
                      ? '${template.fileName}.${template.extension}'
                      : template.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: AppTypography.textFamily,
                    fontFamilyFallback: AppTypography.fallbackFamilies,
                    fontSize: 14,
                    height: 1.25,
                  ),
                ),
              ],
            );
          },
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
    final officeDocument =
        template.type == DocumentFileType.docx ||
        template.type == DocumentFileType.xlsx;
    if (template.previewAsset != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: Colors.white,
          child: Image.asset(
            template.previewAsset!,
            fit: officeDocument ? BoxFit.contain : BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            filterQuality: FilterQuality.high,
            errorBuilder: (context, error, stackTrace) =>
                _TemplatePreviewFallback(template: template),
          ),
        ),
      );
    }
    return _TemplatePreviewFallback(template: template);
  }
}

class _TemplatePreviewFallback extends StatelessWidget {
  const _TemplatePreviewFallback({required this.template});

  final LocalTemplateDefinition template;

  @override
  Widget build(BuildContext context) {
    final color = _templateColor(
      template.type,
    ).resolve(Theme.of(context).colorScheme);
    final title = template.previewLines.firstOrNull ?? template.title;
    final slides = template.type == DocumentFileType.pptx;
    final background = switch (template.id) {
      'business-presentation' => const Color(0xFF93A9E7),
      'project-proposal-pptx' => const Color(0xFFFBFAF8),
      'company-profile' => const Color(0xFFFBFAF8),
      'quarterly-report' => const Color(0xFFFBECEC),
      'pitch-deck' => const Color(0xFFFDF5F6),
      _ => Theme.of(context).colorScheme.surface,
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          border: Border.all(color: color.withValues(alpha: .22)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (template.id == 'business-presentation')
              Positioned(
                left: -30,
                right: -30,
                bottom: -32,
                height: 104,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFF88A3E6),
                    borderRadius: BorderRadius.circular(80),
                  ),
                ),
              ),
            if (template.id == 'project-proposal-pptx')
              Positioned(
                right: -28,
                bottom: -24,
                width: 150,
                height: 72,
                child: Transform.rotate(
                  angle: -.3,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xFFB7E9D3),
                      borderRadius: BorderRadius.circular(50),
                    ),
                  ),
                ),
              ),
            if (template.id == 'quarterly-report' ||
                template.id == 'pitch-deck')
              Positioned(
                right: -24,
                top: -24,
                width: 108,
                height: 108,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF4D9DD),
                    borderRadius: BorderRadius.circular(60),
                  ),
                ),
              ),
            if (!slides)
              Positioned(
                right: 8,
                top: 8,
                child: _TemplateTypeBadge(type: template.type, compact: true),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (slides)
                    Text(
                      template.id == 'business-presentation'
                          ? 'Presentation'
                          : template.category,
                      style: TextStyle(
                        color: template.id == 'business-presentation'
                            ? Colors.white.withValues(alpha: .9)
                            : color,
                        fontSize: 8,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  const Spacer(),
                  Text(
                    title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: template.id == 'business-presentation'
                          ? Colors.white
                          : Theme.of(context).colorScheme.onSurface,
                      fontSize: template.id == 'business-presentation'
                          ? 18
                          : 15,
                      fontWeight: FontWeight.w600,
                      height: 1.05,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    template.previewLines.length > 1
                        ? template.previewLines[1]
                        : template.extension.toUpperCase(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: template.id == 'business-presentation'
                          ? Colors.white.withValues(alpha: .85)
                          : color.withValues(alpha: .72),
                      fontSize: 8,
                      height: 1.1,
                    ),
                  ),
                ],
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
    return DocumentTypeBadge(type: semantic, size: size);
  }
}

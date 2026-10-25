part of 'app_pages.dart';

enum _FileAction {
  open,
  rename,
  duplicate,
  move,
  favorite,
  info,
  share,
  export,
  print,
  delete,
}

Future<bool> _confirmFileDelete(BuildContext context) async {
  final l = AppLocalizations.of(context);
  return await showDialog<bool>(
        context: context,
        animationStyle: AppMotion.dialog(context),
        builder: (context) => AlertDialog(
          title: Text(l.delete),
          content: Text(l.deleteConfirmation),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l.delete),
            ),
          ],
        ),
      ) ??
      false;
}

Future<String?> _fileTextInput(
  BuildContext context,
  String title,
  String value,
) async {
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: .26),
    builder: (sheetContext) => _FileTextInputSheet(
      title: title,
      value: value,
      onClose: () => Navigator.pop(sheetContext),
    ),
  );
}

Future<void> showLibraryFileActions(
  BuildContext context,
  FileItem item, {
  Future<void> Function(FileItem item)? onFavorite,
}) async {
  final l = AppLocalizations.of(context);
  final printable = const {
    DocumentFileType.pdf,
    DocumentFileType.docx,
    DocumentFileType.xlsx,
    DocumentFileType.pptx,
    DocumentFileType.image,
  }.contains(item.type);
  final entries = <(_FileAction, IconData, String)>[
    (_FileAction.rename, Icons.drive_file_rename_outline, l.rename),
    (_FileAction.share, Icons.ios_share_outlined, l.shareTool),
    (_FileAction.print, Icons.print_outlined, l.printTool),
    (_FileAction.info, Icons.info_outline, l.fileInfo),
    (_FileAction.delete, Icons.delete_outline, l.delete),
  ];
  if (onFavorite != null) {
    entries.insert(0, (
      _FileAction.favorite,
      item.isFavorite ? Icons.star : Icons.star_outline,
      l.favorite,
    ));
  }
  final action = await showModalBottomSheet<_FileAction>(
    context: context,
    useRootNavigator: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: .26),
    builder: (sheetContext) => AppActionSheet(
      title: item.name,
      header: _FileActionHeader(
        item: item,
        onClose: () => Navigator.pop(sheetContext),
      ),
      actions: [
        for (final entry in entries)
          AppSheetAction(
            icon: entry.$2,
            label: entry.$3,
            destructive: entry.$1 == _FileAction.delete,
            state: !printable && entry.$1 == _FileAction.print
                ? UiActionState(
                    status: UiActionStatus.unsupported,
                    message: l.singlePdfRequired,
                  )
                : const UiActionState(),
            onTap: () => Navigator.pop(sheetContext, entry.$1),
          ),
      ],
    ),
  );
  if (action == null || !context.mounted) return;
  try {
    final library = LocalDocumentLibrary.instance;
    final service = await library.initialize();
    if (!context.mounted) return;
    if (service == null) throw const PermissionFailure();
    switch (action) {
      case _FileAction.open:
        await library.markOpened(item);
        if (context.mounted) await context.push('/editor', extra: item);
      case _FileAction.rename:
        final name = await _fileTextInput(context, l.rename, item.name);
        if (name == null || name.isEmpty) return;
        final renamed = await service.rename(item, name);
        try {
          await library.repository.save(renamed);
        } catch (_) {
          await service.rename(renamed, item.name);
          rethrow;
        }
      case _FileAction.duplicate:
        final copy = await service.importBytes(
          bytes: await service.read(item),
          name: item.name,
        );
        await library.repository.save(copy);
      case _FileAction.move:
        final folder = await _fileTextInput(
          context,
          l.folderName,
          item.folderId ?? '',
        );
        if (folder == null || folder.isEmpty) return;
        await library.repository.save(item.copyWith(folderId: folder));
      case _FileAction.favorite:
        await onFavorite?.call(item);
      case _FileAction.info:
        await showModalBottomSheet<void>(
          context: context,
          useRootNavigator: true,
          isScrollControlled: true,
          sheetAnimationStyle: AppMotion.sheet(context),
          backgroundColor: Colors.transparent,
          barrierColor: Colors.black.withValues(alpha: .26),
          builder: (_) => _FileInfoSheet(item: item),
        );
      case _FileAction.share:
        final bytes = Uint8List.fromList(await service.read(item));
        if (context.mounted) {
          await DocumentHandoff.share(context, bytes, item.name);
        }
      case _FileAction.export:
        await DocumentHandoff.export(
          Uint8List.fromList(await service.read(item)),
          item.name,
        );
      case _FileAction.print:
        const tool = OfflineDocumentToolService();
        final password = item.type == DocumentFileType.pdf
            ? await promptPdfPassword(context, item, tool)
            : '';
        if (password == null || !context.mounted) return;
        final bytes = await tool.printablePdf(item, password: password);
        if (!context.mounted) return;
        await WordPrintSheet.show(
          context,
          pdf: bytes,
          name: item.name,
          service: const WordPrintService(),
        );
      case _FileAction.delete:
        if (!await _confirmFileDelete(context)) return;
        await service.delete(item);
        await library.repository.delete(item.id);
    }
  } catch (_) {
    if (context.mounted) {
      AppAnnouncementBar.show(
        context,
        message: action == _FileAction.rename ? l.renameFailed : l.actionFailed,
        kind: AppAnnouncementKind.error,
      );
    }
  }
}

class _FileTextInputSheet extends StatefulWidget {
  const _FileTextInputSheet({
    required this.title,
    required this.value,
    required this.onClose,
  });

  final String title;
  final String value;
  final VoidCallback onClose;

  @override
  State<_FileTextInputSheet> createState() => _FileTextInputSheetState();
}

class _FileTextInputSheetState extends State<_FileTextInputSheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() => Navigator.pop(context, _controller.text.trim());

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      minimum: AppLayout.safeAreaMinimum,
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            22,
            7,
            22,
            10 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 3,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 13),
              Text(
                widget.title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppTypography.displayFamily,
                  fontFamilyFallback: AppTypography.fallbackFamilies,
                  color: scheme.onSurface,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 15),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: TextField(
                  controller: _controller,
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _save(),
                  style: TextStyle(
                    fontFamily: AppTypography.textFamily,
                    fontFamilyFallback: AppTypography.fallbackFamilies,
                    color: scheme.onSurface,
                    fontSize: 16,
                  ),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: widget.onClose,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: Text(l.cancel),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _save,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: Text(l.save),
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

class _FileInfoSheet extends StatelessWidget {
  const _FileInfoSheet({required this.item});

  final FileItem item;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isVietnamese = Localizations.localeOf(context).languageCode == 'vi';
    final details = <(String, String)>[
      (isVietnamese ? 'Loại' : 'Type', item.type.name.toUpperCase()),
      (l.sizeLabel, _fileSize(item.sizeBytes)),
      (isVietnamese ? 'Đã sửa' : 'Modified', _shortDate(item.modifiedAt)),
      (l.appFolder, item.folderId ?? l.appFolder),
    ];
    return SafeArea(
      top: false,
      minimum: AppLayout.safeAreaMinimum,
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 7, 22, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 3,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 13),
              Text(
                l.fileInfo,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppTypography.displayFamily,
                  fontFamilyFallback: AppTypography.fallbackFamilies,
                  color: scheme.onSurface,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 15),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 48,
                        height: 62,
                        child: _FileThumbnail(item: item, compactPage: true),
                      ),
                      const SizedBox(width: 12),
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
                                fontFamilyFallback:
                                    AppTypography.fallbackFamilies,
                                color: scheme.onSurface,
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${_shortDate(item.modifiedAt)} · ${_fileSize(item.sizeBytes)}',
                              style: TextStyle(
                                fontFamily: AppTypography.textFamily,
                                fontFamilyFallback:
                                    AppTypography.fallbackFamilies,
                                color: scheme.onSurfaceVariant,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    for (var index = 0; index < details.length; index++) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                details[index].$1,
                                style: TextStyle(
                                  fontFamily: AppTypography.textFamily,
                                  fontFamilyFallback:
                                      AppTypography.fallbackFamilies,
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            Flexible(
                              child: Text(
                                details[index].$2,
                                textAlign: TextAlign.right,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: AppTypography.textFamily,
                                  fontFamilyFallback:
                                      AppTypography.fallbackFamilies,
                                  color: scheme.onSurface,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (index != details.length - 1)
                        Divider(
                          height: 1,
                          thickness: 1,
                          color: scheme.outlineVariant.withValues(alpha: .35),
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                child: Text(l.close),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileActionHeader extends ConsumerWidget {
  const _FileActionHeader({required this.item, required this.onClose});

  final FileItem item;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showExtensions = ref.watch(showExtensionsProvider);
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 52,
          height: 64,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLowest,
            border: Border.all(color: scheme.outlineVariant),
            borderRadius: BorderRadius.circular(5),
          ),
          child: _FileThumbnail(item: item, large: true, compactPage: true),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                _displayName(item, showExtensions),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.displayFamily,
                  fontFamilyFallback: AppTypography.fallbackFamilies,
                  color: scheme.onSurface,
                  fontSize: 17,
                  fontWeight: FontWeight.w400,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${_shortDate(item.modifiedAt)} · ${_fileSize(item.sizeBytes)}',
                style: TextStyle(
                  fontFamily: AppTypography.textFamily,
                  fontFamilyFallback: AppTypography.fallbackFamilies,
                  color: scheme.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        InkWell(
          onTap: onClose,
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            width: 38,
            height: 38,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: AppIconifyMaterial(
                Icons.close,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

String _shortDate(DateTime date) => '${date.day}/${date.month}/${date.year}';

String _fileSize(int bytes) {
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1024) return '${(bytes / 1024).round()} KB';
  return '$bytes B';
}

part of 'app_pages.dart';

enum _FileAction {
  open,
  rename,
  duplicate,
  move,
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
  final controller = TextEditingController(text: value);
  final l = AppLocalizations.of(context);
  final route = DialogRoute<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(controller: controller, autofocus: true),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, controller.text.trim()),
          child: Text(l.save),
        ),
      ],
    ),
  );
  final result = await Navigator.of(context).push(route);
  await route.completed;
  controller.dispose();
  return result;
}

Future<void> showLibraryFileActions(BuildContext context, FileItem item) async {
  final l = AppLocalizations.of(context);
  final pdf =
      item.type == DocumentFileType.pdf && item.location is SandboxLocation;
  final entries = <(_FileAction, IconData, String)>[
    (_FileAction.rename, Icons.drive_file_rename_outline, l.rename),
    (_FileAction.share, Icons.ios_share_outlined, l.shareTool),
    (_FileAction.print, Icons.print_outlined, l.printTool),
    (_FileAction.info, Icons.info_outline, l.fileInfo),
    (_FileAction.delete, Icons.delete_outline, l.delete),
  ];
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
            state: !pdf && entry.$1 == _FileAction.print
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
      case _FileAction.info:
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(item.name),
            content: Text(
              '${item.type.name.toUpperCase()} · ${item.sizeBytes} B\n${item.modifiedAt}\n${item.folderId ?? l.appFolder}',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l.close),
              ),
            ],
          ),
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
        final password = await promptPdfPassword(context, item, tool);
        if (password == null) return;
        final bytes = await tool.printablePdf(item, password: password);
        await Printing.layoutPdf(onLayout: (_) async => bytes);
      case _FileAction.delete:
        if (!await _confirmFileDelete(context)) return;
        await service.delete(item);
        await library.repository.delete(item.id);
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            action == _FileAction.rename ? l.renameFailed : l.actionFailed,
          ),
        ),
      );
    }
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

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
  String _query = '';
  bool _byName = false;
  UiLoadStatus _status = UiLoadStatus.loading;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await LocalDocumentLibrary.instance.initialize();
      final files = await LocalDocumentLibrary.instance.repository.list();
      if (mounted) {
        setState(() {
          _files = files
              .where((f) => widget.args.types.contains(f.type))
              .toList();
          _status = UiLoadStatus.ready;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _status = UiLoadStatus.error);
    }
  }

  Future<void> _import() async {
    try {
      final files = await const ToolFilePicker().pickFromDevice(
        ToolFilePickerSpec(types: widget.args.types),
      );
      if (mounted && files.isNotEmpty) context.pop(files.single);
    } catch (_) {
      if (mounted) setState(() => _status = UiLoadStatus.permission);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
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
      appBar: AppBar(title: Text(l.chooseFile)),
      body: AppGradientBackground(
        child: SafeArea(
          child: ListView(
            padding: AppLayout.pagePadding,
            children: [
              TextField(
                decoration: InputDecoration(
                  hintText: l.search,
                  prefixIcon: const AppIconifyMaterial(Icons.search),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
              ListTile(
                leading: const AppIconifyMaterial(Icons.folder_open),
                title: Text(l.deviceFiles),
                subtitle: Text('${l.localCopyNotice}\n${l.deviceFilesHelp}'),
                onTap: _import,
              ),
              AppSectionHeader(
                title: l.appFolder,
                action: TextButton(
                  onPressed: () => setState(() => _byName = !_byName),
                  child: Text(_byName ? l.nameLabel : l.recent),
                ),
              ),
              if (_status != UiLoadStatus.ready)
                AppStatusView(
                  status: _status,
                  title: _status == UiLoadStatus.loading
                      ? l.loading
                      : l.permissionTitle,
                  message: _status == UiLoadStatus.loading
                      ? l.loading
                      : l.permissionMessage,
                  action: TextButton(onPressed: _load, child: Text(l.retry)),
                )
              else if (files.isEmpty)
                AppEmptyState(
                  icon: Icons.folder_open,
                  title: l.files,
                  message: l.noFiles,
                )
              else
                for (final item in files)
                  ListTile(
                    leading: _DocumentTypeIcon(item.type),
                    title: Text(item.name),
                    onTap: () => context.pop(item),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

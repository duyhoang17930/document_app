part of 'app_pages.dart';

class ToolInputPage extends StatefulWidget {
  const ToolInputPage({
    required this.args,
    this.wordPdf = const WordPdfService(),
    this.wordPdfPublisher = const WordPdfPublisher(),
    super.key,
  });

  final ToolInputArgs args;
  final WordPdfService wordPdf;
  final WordPdfPublisher wordPdfPublisher;

  @override
  State<ToolInputPage> createState() => _ToolInputPageState();
}

class _ToolInputPageState extends State<ToolInputPage> {
  List<FileItem> _items = const [];
  List<FileItem> _available = const [];
  int _loadVersion = 0;
  bool _loadFailed = false;
  bool _picking = false;
  final Set<String> _selected = <String>{};
  String _query = '';
  String _sort = 'Recent';
  bool _loading = true;
  bool _busy = false;
  bool _cancelRequested = false;
  WordPdfDialogSession<FileItem>? _wordPdfDialog;
  String? _progressLabel;

  bool get _multiSelect => _contract.multiple;

  @override
  void initState() {
    super.initState();
    final initial = widget.args.initialFile;
    if (initial != null && _accepts(initial)) _selected.add(initial.id);
    _load();
  }

  @override
  void dispose() {
    _wordPdfDialog?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final version = ++_loadVersion;
    try {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();
      final all = await library.repository.list();
      final items =
          all
              .where(_accepts)
              .where(
                (item) =>
                    item.name.toLowerCase().contains(_query.toLowerCase()),
              )
              .toList()
            ..sort((left, right) {
              return switch (_sort) {
                'Name' => left.name.toLowerCase().compareTo(
                  right.name.toLowerCase(),
                ),
                'Size' => right.sizeBytes.compareTo(left.sizeBytes),
                _ => (right.lastOpenedAt ?? right.modifiedAt).compareTo(
                  left.lastOpenedAt ?? left.modifiedAt,
                ),
              };
            });
      if (mounted && version == _loadVersion) {
        setState(() {
          _available = all.where(_accepts).toList();
          _selected.retainAll(_available.map((f) => f.id));
          _items = items;
          _loading = false;
          _loadFailed = false;
        });
      }
    } catch (_) {
      if (mounted && version == _loadVersion) {
        setState(() {
          _loading = false;
          _loadFailed = true;
        });
      }
    }
  }

  ToolContract get _contract => ToolContract.forAction(widget.args.action);
  bool _accepts(FileItem item) => _contract.accepts(item);
  ToolFilePickerSpec get _pickerSpec => _contract.picker;

  void _select(FileItem item) {
    setState(() {
      if (_multiSelect) {
        if (!_selected.add(item.id)) _selected.remove(item.id);
      } else {
        _selected
          ..clear()
          ..add(item.id);
      }
    });
  }

  Future<void> _execute() async {
    if (_busy || _selected.isEmpty) return;
    final items = [
      for (final id in _selected) ..._available.where((item) => item.id == id),
    ];
    if (!_contract.acceptsSelection(items)) return;
    setState(() {
      _busy = true;
      _cancelRequested = false;
      _progressLabel = AppLocalizations.of(context).wordPdfPreparing;
    });
    try {
      if (widget.args.action == 'wordToPdf' &&
          items.single.type == DocumentFileType.docx) {
        await _convertSelectedWord(items.single);
        return;
      }
      if (await LocalDocumentLibrary.instance.initialize() == null) {
        throw StateError('Local storage is unavailable.');
      }
      final tool = const OfflineDocumentToolService();
      switch (widget.args.action) {
        case 'annotate':
        case 'sign':
          if (mounted) {
            await context.push(
              '/editor?mode=${widget.args.action == 'sign' ? 'Sign' : 'Annotate'}',
              extra: items.single,
            );
          }
          return;
        case 'lock':
          final credentials = await _promptLockCredentials();
          if (credentials == null) return;
          final bytes = await tool.lockPdf(
            items.single,
            userPassword: credentials.$1,
            ownerPassword: credentials.$2,
            options: credentials.$3,
          );
          await _showOutput(
            ToolOutputPart(
              bytes: bytes,
              type: DocumentFileType.pdf,
              name: '${_withoutExtension(items.single.name)}-locked.pdf',
              previewPassword: credentials.$1,
            ),
          );
          return;
        case 'unlock':
          final password = await _promptPassword(
            locking: false,
            title: 'Unlock PDF',
            allowEmpty: false,
          );
          if (password == null) return;
          final bytes = await tool.unlockPdf(items.single, password: password);
          await _showOutput(
            ToolOutputPart(
              bytes: bytes,
              type: DocumentFileType.pdf,
              name: '${_withoutExtension(items.single.name)}-unlocked.pdf',
            ),
          );
          return;
        case 'imageToPdf':
          final bytes = await tool.imagesToPdf(
            items,
            onProgress: _updateProgress,
            isCancelled: () => _cancelRequested,
          );
          await _showOutput(
            ToolOutputPart(
              bytes: bytes,
              type: DocumentFileType.pdf,
              name: 'Images-${DateTime.now().millisecondsSinceEpoch}.pdf',
            ),
          );
          return;
        case 'wordToPdf':
        case 'excelToPdf':
        case 'pptToPdf':
          final source = items.single;
          if (!mounted) return;
          _setProgress(
            source.type == DocumentFileType.docx
                ? AppLocalizations.of(context).wordPdfConverting
                : 'Converting document…',
          );
          if (!mounted) return;
          final layout = source.type == DocumentFileType.xlsx
              ? await chooseSpreadsheetPdfLayout(context)
              : true;
          if (layout == null) return;
          final bytes = await tool.officeToPdf(
            source,
            preserveSpreadsheetLayout: layout,
          );
          if (_cancelRequested || !mounted) throw const WordPdfCancelled();
          await _showOutput(
            ToolOutputPart(
              bytes: bytes,
              type: DocumentFileType.pdf,
              name: '${_withoutExtension(source.name)}.pdf',
            ),
          );
          return;
        case 'pdfToWord':
          final source = items.single;
          final bytes = await tool.pdfToWord(source);
          await _showOutput(
            ToolOutputPart(
              bytes: bytes,
              type: DocumentFileType.docx,
              name: '${_withoutExtension(source.name)}.docx',
            ),
          );
          return;
        case 'pdfToImage':
          final source = items.single;
          final password = await _pdfPassword(source, tool);
          if (password == null) return;
          final images = await tool.pdfToImages(
            source,
            password: password,
            onProgress: _updateProgress,
            isCancelled: () => _cancelRequested,
          );
          final outputs = [
            for (var i = 0; i < images.length; i++)
              ToolOutputPart(
                bytes: images[i],
                type: DocumentFileType.image,
                name: '${_withoutExtension(source.name)}-page-${i + 1}.png',
              ),
          ];
          await _showOutput(outputs.first, more: outputs.skip(1).toList());
          return;
        case 'merge':
          final ordered = await _chooseMergeOrder(items);
          if (ordered == null) return;
          final passwords = <String, String>{};
          for (final item in ordered) {
            final password = await _pdfPassword(item, tool);
            if (password == null) return;
            passwords[item.id] = password;
          }
          final bytes = await tool.mergePdfs(
            ordered,
            passwords: passwords,
            onProgress: _updateProgress,
            isCancelled: () => _cancelRequested,
          );
          await _showOutput(
            ToolOutputPart(
              bytes: bytes,
              type: DocumentFileType.pdf,
              name: 'Merged-${DateTime.now().millisecondsSinceEpoch}.pdf',
            ),
          );
          return;
        case 'split':
          final source = items.single;
          final splitOptions = await _promptSplitOptions();
          if (splitOptions == null) return;
          final pages = await tool.splitPdf(
            source,
            startPage: splitOptions.$1,
            endPage: splitOptions.$2,
            password: splitOptions.$3,
            onProgress: _updateProgress,
            isCancelled: () => _cancelRequested,
          );
          await _showOutput(
            ToolOutputPart(
              bytes: pages.first,
              type: DocumentFileType.pdf,
              name:
                  '${_withoutExtension(source.name)}-page-${splitOptions.$1 ?? 1}.pdf',
            ),
            more: [
              for (var index = 1; index < pages.length; index++)
                ToolOutputPart(
                  bytes: pages[index],
                  type: DocumentFileType.pdf,
                  name:
                      '${_withoutExtension(source.name)}-page-${(splitOptions.$1 ?? 1) + index}.pdf',
                ),
            ],
          );
          return;
        case 'share':
          final source = items.single;
          final bytes = await tool.readBytes(source);
          if (mounted) await DocumentHandoff.share(context, bytes, source.name);
          return;
        case 'print':
          final source = items.single;
          final password = source.type == DocumentFileType.pdf
              ? await _pdfPassword(source, tool)
              : '';
          if (password == null) return;
          final bytes = await tool.printablePdf(
            source,
            password: password,
            onProgress: _updateProgress,
          );
          await _showOutput(
            ToolOutputPart(
              bytes: bytes,
              type: DocumentFileType.pdf,
              name: source.type == DocumentFileType.pdf
                  ? source.name
                  : '${_withoutExtension(source.name)}.pdf',
            ),
          );
          return;
        case 'compress':
          final bytes = await tool.compressFiles(
            items,
            onProgress: _updateProgress,
            isCancelled: () => _cancelRequested,
          );
          await _showOutput(
            ToolOutputPart(
              bytes: bytes,
              type: DocumentFileType.unknown,
              name: 'Archive-${DateTime.now().millisecondsSinceEpoch}.zip',
            ),
          );
          return;
        case 'ocr':
          final source = items.single;
          final password = source.type == DocumentFileType.pdf
              ? await _pdfPassword(source, tool)
              : '';
          if (password == null) return;
          final sourceBytes = await tool.readBytes(source);
          final ocrService = const OfflineOcrService();
          if (!ocrService.isSupported) {
            throw const OcrFailure(
              'Offline OCR is supported on Android and iOS only.',
            );
          }
          final pages = source.type == DocumentFileType.pdf
              ? await ocrService.rasterizePdf(
                  sourceBytes,
                  password: password,
                  onProgress: _updateProgress,
                  isCancelled: () => _cancelRequested,
                )
              : [
                  OcrImagePage(
                    bytes: sourceBytes,
                    name: source.name,
                    pageIndex: 0,
                  ),
                ];
          if (mounted) {
            await context.push(
              '/ocr-review',
              extra: OcrReviewArgs(
                pages: pages,
                baseName: _withoutExtension(source.name),
              ),
            );
          }
          return;
      }
    } on UnsupportedError {
      if (mounted) {
        _showMessage(AppLocalizations.of(context).wordPdfUnavailable);
      }
    } on WordPdfCancelled {
      // No output is published when the user cancels.
    } on PdfToolCancelled {
      if (mounted) _showMessage('PDF operation cancelled.');
    } on PdfToolFailure catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (error) {
      if (mounted) _showMessage(AppLocalizations.of(context).actionFailed);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progressLabel = null;
        });
      }
    }
  }

  String _withoutExtension(String value) =>
      value.replaceFirst(RegExp(r'\.[^.]+$'), '');

  void _setProgress(String message) {
    if (mounted) setState(() => _progressLabel = message);
  }

  Future<void> _showOutput(
    ToolOutputPart primary, {
    List<ToolOutputPart> more = const [],
  }) async {
    if (!mounted) return;
    await context.push(
      '/tool-preview',
      extra: ToolOutputDraft(primary: primary, more: more),
    );
  }

  void _updateProgress(int completed, int total) {
    if (!mounted) return;
    setState(() {
      _progressLabel = total > 0
          ? 'Processing $completed of $total…'
          : 'Processing…';
    });
  }

  Future<List<FileItem>?> _chooseMergeOrder(List<FileItem> items) async {
    final ordered = List<FileItem>.from(items);
    return showDialog<List<FileItem>>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(AppLocalizations.of(context).uiArrangeMergeOrder),
              content: SizedBox(
                width: 420,
                height: 320,
                child: ReorderableListView.builder(
                  itemCount: ordered.length,
                  onReorder: (oldIndex, newIndex) {
                    setDialogState(() {
                      if (oldIndex < newIndex) newIndex -= 1;
                      final item = ordered.removeAt(oldIndex);
                      ordered.insert(newIndex, item);
                    });
                  },
                  itemBuilder: (context, index) {
                    final item = ordered[index];
                    return ListTile(
                      key: ValueKey(item.id),
                      leading: Text('${index + 1}'),
                      title: Text(item.name),
                      trailing: const AppIconifyMaterial(Icons.drag_handle),
                    );
                  },
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text(AppLocalizations.of(context).cancel),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(
                    dialogContext,
                    List<FileItem>.from(ordered),
                  ),
                  child: Text(AppLocalizations.of(context).editorMerge),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<(int?, int?, String)?> _promptSplitOptions() async {
    final startController = TextEditingController();
    final endController = TextEditingController();
    final passwordController = TextEditingController();
    var everyPage = true;
    var obscure = true;
    String? error;
    final dialogRoute = DialogRoute<(int?, int?, String)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: Text(AppLocalizations.of(context).splitPdf),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      AppLocalizations.of(context).uiCreateOnePDFPerPage,
                    ),
                    value: everyPage,
                    onChanged: (value) => setDialogState(() {
                      everyPage = value;
                      error = null;
                    }),
                  ),
                  if (!everyPage)
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: startController,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: AppLocalizations.of(
                                context,
                              ).uiStartPage,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: TextField(
                            controller: endController,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: AppLocalizations.of(context).uiEndPage,
                            ),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: passwordController,
                    obscureText: obscure,
                    decoration: InputDecoration(
                      labelText: AppLocalizations.of(
                        context,
                      ).uiPDFPasswordOptional,
                      suffixIcon: IconButton(
                        onPressed: () =>
                            setDialogState(() => obscure = !obscure),
                        icon: AppIconifyMaterial(
                          obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.sm),
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(AppLocalizations.of(context).cancel),
              ),
              FilledButton(
                onPressed: () {
                  if (everyPage) {
                    Navigator.pop(dialogContext, (
                      null,
                      null,
                      passwordController.text,
                    ));
                    return;
                  }
                  final start = int.tryParse(startController.text.trim());
                  final end = int.tryParse(endController.text.trim());
                  if (start == null ||
                      end == null ||
                      start < 1 ||
                      end < start) {
                    setDialogState(
                      () => error = 'Enter a valid inclusive page range.',
                    );
                    return;
                  }
                  Navigator.pop(dialogContext, (
                    start,
                    end,
                    passwordController.text,
                  ));
                },
                child: Text(AppLocalizations.of(context).uiSplit),
              ),
            ],
          );
        },
      ),
    );
    final result = await Navigator.of(context).push(dialogRoute);
    await dialogRoute.completed;
    startController.dispose();
    endController.dispose();
    passwordController.dispose();
    return result;
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<(String, String?, PdfLockOptions)?> _promptLockCredentials() async {
    final userController = TextEditingController();
    final ownerController = TextEditingController();
    var obscureUser = true;
    var obscureOwner = true;
    var allowPrinting = true;
    var allowCopying = false;
    var allowEditing = false;
    var allowAnnotations = false;
    final dialogRoute = DialogRoute<(String, String?, PdfLockOptions)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(AppLocalizations.of(context).lockPdf),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: userController,
                  obscureText: obscureUser,
                  autofocus: true,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).uiUserPassword,
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setDialogState(() => obscureUser = !obscureUser),
                      icon: AppIconifyMaterial(
                        obscureUser
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: ownerController,
                  obscureText: obscureOwner,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(
                      context,
                    ).uiOwnerPasswordOptional,
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setDialogState(() => obscureOwner = !obscureOwner),
                      icon: AppIconifyMaterial(
                        obscureOwner
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(AppLocalizations.of(context).uiAllowPrinting),
                  value: allowPrinting,
                  onChanged: (value) =>
                      setDialogState(() => allowPrinting = value ?? false),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(AppLocalizations.of(context).uiAllowCopying),
                  value: allowCopying,
                  onChanged: (value) =>
                      setDialogState(() => allowCopying = value ?? false),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    AppLocalizations.of(context).uiAllowContentEditing,
                  ),
                  value: allowEditing,
                  onChanged: (value) =>
                      setDialogState(() => allowEditing = value ?? false),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(AppLocalizations.of(context).uiAllowAnnotations),
                  value: allowAnnotations,
                  onChanged: (value) =>
                      setDialogState(() => allowAnnotations = value ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(AppLocalizations.of(context).cancel),
            ),
            FilledButton(
              onPressed: userController.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(dialogContext, (
                      userController.text,
                      ownerController.text.trim().isEmpty
                          ? null
                          : ownerController.text,
                      PdfLockOptions(
                        allowPrinting: allowPrinting,
                        allowCopying: allowCopying,
                        allowEditing: allowEditing,
                        allowAnnotations: allowAnnotations,
                      ),
                    )),
              child: Text(AppLocalizations.of(context).uiLock),
            ),
          ],
        ),
      ),
    );
    final result = await Navigator.of(context).push(dialogRoute);
    await dialogRoute.completed;
    userController.dispose();
    ownerController.dispose();
    return result;
  }

  Future<String?> _pdfPassword(
    FileItem item,
    OfflineDocumentToolService tool,
  ) => promptPdfPassword(context, item, tool);

  Future<String?> _promptPassword({
    required bool locking,
    required String title,
    required bool allowEmpty,
  }) async {
    final controller = TextEditingController();
    var obscure = true;
    final dialogRoute = DialogRoute<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: Text(title),
            content: TextField(
              controller: controller,
              obscureText: obscure,
              autofocus: true,
              onChanged: (_) => setDialogState(() {}),
              decoration: InputDecoration(
                hintText: AppLocalizations.of(context).uiPassword,
                suffixIcon: IconButton(
                  tooltip: obscure ? 'Show password' : 'Hide password',
                  onPressed: () => setDialogState(() => obscure = !obscure),
                  icon: AppIconifyMaterial(
                    obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(AppLocalizations.of(context).cancel),
              ),
              FilledButton(
                onPressed: !allowEmpty && controller.text.trim().isEmpty
                    ? null
                    : () => Navigator.pop(context, controller.text),
                child: Text(locking ? 'Complete' : 'Continue'),
              ),
            ],
          );
        },
      ),
    );
    final password = await Navigator.of(context).push(dialogRoute);
    await dialogRoute.completed;
    controller.dispose();
    return password;
  }

  Future<void> _pickExternal() async {
    if (_busy || _picking) return;
    setState(() => _picking = true);
    try {
      final imported = await const ToolFilePicker().pickFromDevice(_pickerSpec);
      if (!mounted) return;
      setState(() {
        if (!_multiSelect && imported.isNotEmpty) _selected.clear();
        _selected.addAll(imported.where(_accepts).map((f) => f.id));
      });
      await _load();
    } catch (_) {
      if (mounted) _showMessage(AppLocalizations.of(context).importFailed);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedCount = _selected.length;
    return Scaffold(
      appBar: AppBar(title: Text(widget.args.label)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                if (const {
                  'wordToPdf',
                  'excelToPdf',
                  'pptToPdf',
                  'pdfToWord',
                }.contains(widget.args.action))
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: Text(AppLocalizations.of(context).conversionLimit),
                  ),
                if (_loadFailed)
                  AppEmptyState(
                    icon: Icons.error_outline,
                    title: AppLocalizations.of(context).actionFailed,
                    message: AppLocalizations.of(context).retry,
                    action: TextButton(
                      onPressed: _load,
                      child: Text(AppLocalizations.of(context).retry),
                    ),
                  ),
                Text(
                  AppLocalizations.of(
                    context,
                  ).uiSelectedFileCount(selectedCount),
                ),
                if (_items.isEmpty)
                  AppEmptyState(
                    icon: Icons.folder_open_outlined,
                    title: AppLocalizations.of(context).files,
                    message: AppLocalizations.of(context).noFiles,
                  ),
                TextField(
                  decoration: InputDecoration(
                    hintText: AppLocalizations.of(context).search,
                    prefixIcon: const AppIconifyMaterial(Icons.search),
                  ),
                  onChanged: (value) {
                    _query = value;
                    _load();
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy || _picking ? null : _pickExternal,
                        icon: const AppIconifyMaterial(
                          Icons.cloud_upload_outlined,
                        ),
                        label: Text(
                          AppLocalizations.of(context).uiAddFromDeviceOrICloud,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    DropdownButton<String>(
                      value: _sort,
                      items: [
                        DropdownMenuItem(
                          value: 'Recent',
                          child: Text(AppLocalizations.of(context).recent),
                        ),
                        DropdownMenuItem(
                          value: 'Name',
                          child: Text(AppLocalizations.of(context).nameLabel),
                        ),
                        DropdownMenuItem(
                          value: 'Size',
                          child: Text(AppLocalizations.of(context).sizeLabel),
                        ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() => _sort = value);
                        _load();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  _multiSelect
                      ? AppLocalizations.of(
                          context,
                        ).uiSelectMinimumFiles(_contract.minimum)
                      : AppLocalizations.of(context).uiSelectOneFile,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: AppSpacing.md),
                for (final item in _items)
                  Card(
                    child: ListTile(
                      leading: _DocumentTypeIcon(item.type),
                      title: Text(item.name),
                      subtitle: Text('${item.sizeBytes} bytes'),
                      trailing: _multiSelect
                          ? Checkbox(
                              value: _selected.contains(item.id),
                              onChanged: _busy ? null : (_) => _select(item),
                            )
                          : AppIconifyMaterial(
                              _selected.contains(item.id)
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_unchecked,
                              color: _selected.contains(item.id)
                                  ? Theme.of(context).colorScheme.primary
                                  : null,
                            ),
                      onTap: _busy ? null : () => _select(item),
                    ),
                  ),
                const SizedBox(height: AppSpacing.md),
                FilledButton.icon(
                  onPressed: _busy
                      ? () {
                          _wordPdfDialog?.task.cancel();
                          setState(() => _cancelRequested = true);
                        }
                      : !_contract.acceptsSelection(
                          _available
                              .where((f) => _selected.contains(f.id))
                              .toList(),
                        )
                      ? null
                      : _execute,
                  icon: _busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const AppIconifyMaterial(Icons.play_arrow_outlined),
                  label: Text(
                    _busy
                        ? '${_progressLabel ?? AppLocalizations.of(context).wordPdfPreparing} ? ${AppLocalizations.of(context).uiCancelProcessing}'
                        : AppLocalizations.of(context).uiContinue,
                  ),
                ),
              ],
            ),
    );
  }
}

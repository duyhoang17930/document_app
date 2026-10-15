part of 'app_pages.dart';

class ToolInputPage extends StatefulWidget {
  const ToolInputPage({required this.args, super.key});

  final ToolInputArgs args;

  @override
  State<ToolInputPage> createState() => _ToolInputPageState();
}

class _ToolInputPageState extends State<ToolInputPage> {
  List<FileItem> _items = const [];
  final Set<String> _selected = <String>{};
  String _query = '';
  String _sort = 'Recent';
  bool _loading = true;
  bool _busy = false;
  bool _cancelRequested = false;
  String? _progressLabel;

  bool get _multiSelect =>
      const {'merge', 'imageToPdf', 'compress'}.contains(widget.args.action);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final library = LocalDocumentLibrary.instance;
    await library.initialize();
    final all = await library.repository.list();
    final items =
        all
            .where(_accepts)
            .where(
              (item) => item.name.toLowerCase().contains(_query.toLowerCase()),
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
    if (mounted) {
      setState(() {
        _items = items;
        _loading = false;
      });
    }
  }

  bool _accepts(FileItem item) {
    return switch (widget.args.action) {
      'wordToPdf' => item.type == DocumentFileType.docx,
      'excelToPdf' => item.type == DocumentFileType.xlsx,
      'pptToPdf' => item.type == DocumentFileType.pptx,
      'imageToPdf' => item.type == DocumentFileType.image,
      'pdfToWord' ||
      'pdfToImage' ||
      'merge' ||
      'split' ||
      'annotate' ||
      'sign' ||
      'lock' ||
      'unlock' => item.type == DocumentFileType.pdf,
      'print' || 'share' => item.type != DocumentFileType.unknown,
      'compress' => true,
      'ocr' =>
        item.type == DocumentFileType.image ||
            item.type == DocumentFileType.pdf,
      _ => false,
    };
  }

  ToolFilePickerSpec get _pickerSpec => switch (widget.args.action) {
    'wordToPdf' => const ToolFilePickerSpec(types: {DocumentFileType.docx}),
    'excelToPdf' => const ToolFilePickerSpec(types: {DocumentFileType.xlsx}),
    'pptToPdf' => const ToolFilePickerSpec(types: {DocumentFileType.pptx}),
    'imageToPdf' => const ToolFilePickerSpec(
      types: {DocumentFileType.image},
      allowMultiple: true,
    ),
    'pdfToWord' ||
    'pdfToImage' ||
    'merge' ||
    'split' ||
    'annotate' ||
    'sign' ||
    'lock' ||
    'unlock' => ToolFilePickerSpec(
      types: const {DocumentFileType.pdf},
      allowMultiple: widget.args.action == 'merge',
    ),
    'print' || 'share' => const ToolFilePickerSpec(
      types: {
        DocumentFileType.pdf,
        DocumentFileType.docx,
        DocumentFileType.xlsx,
        DocumentFileType.pptx,
        DocumentFileType.image,
      },
    ),
    'compress' => const ToolFilePickerSpec(
      types: {
        DocumentFileType.docx,
        DocumentFileType.xlsx,
        DocumentFileType.pptx,
        DocumentFileType.pdf,
        DocumentFileType.image,
        DocumentFileType.unknown,
      },
      allowUnknown: true,
      allowMultiple: true,
    ),
    'ocr' => const ToolFilePickerSpec(
      types: {DocumentFileType.image, DocumentFileType.pdf},
    ),
    _ => const ToolFilePickerSpec(types: {}),
  };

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
      for (final id in _selected) ..._items.where((item) => item.id == id),
    ];
    if (!_multiSelect && items.length != 1) return;
    setState(() {
      _busy = true;
      _cancelRequested = false;
      _progressLabel = 'Preparing PDF…';
    });
    try {
      if (await LocalDocumentLibrary.instance.initialize() == null) {
        throw StateError('Local storage is unavailable.');
      }
      final tool = const OfflineDocumentToolService();
      switch (widget.args.action) {
        case 'annotate':
        case 'sign':
          await tool.validateInput(
            items.single,
            allowedTypes: const {DocumentFileType.pdf},
          );
          if (mounted) {
            context.pop();
            context.push('/editor', extra: items.single);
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
          _setProgress('Converting document…');
          final bytes = await tool.officeToPdf(source);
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
          final bytes = await tool.pdfToImage(source);
          await _showOutput(
            ToolOutputPart(
              bytes: bytes,
              type: DocumentFileType.image,
              name: '${_withoutExtension(source.name)}-page-1.png',
            ),
          );
          return;
        case 'merge':
          final ordered = await _chooseMergeOrder(items);
          if (ordered == null) return;
          final bytes = await tool.mergePdfs(
            ordered,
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
              name: '${_withoutExtension(source.name)}-page-1.pdf',
            ),
            more: [
              for (var index = 1; index < pages.length; index++)
                ToolOutputPart(
                  bytes: pages[index],
                  type: DocumentFileType.pdf,
                  name:
                      '${_withoutExtension(source.name)}-page-${index + 1}.pdf',
                ),
            ],
          );
          return;
        case 'print':
        case 'share':
          final source = items.single;
          final bytes = await tool.printablePdf(
            source,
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
    } on PdfToolCancelled {
      if (mounted) _showMessage('PDF operation cancelled.');
    } catch (error) {
      if (mounted) _showMessage('Could not complete the tool: $error');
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
              title: const Text('Arrange merge order'),
              content: SizedBox(
                width: 420,
                height: 320,
                child: ReorderableListView.builder(
                  itemCount: ordered.length,
                  onReorder: (oldIndex, newIndex) {
                    setDialogState(() {
                      if (newIndex > oldIndex) newIndex--;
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
                      trailing: const Icon(Icons.drag_handle),
                    );
                  },
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(
                    dialogContext,
                    List<FileItem>.from(ordered),
                  ),
                  child: const Text('Merge'),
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
    final result = await showDialog<(int?, int?, String)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Split PDF'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Create one PDF per page'),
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
                            decoration: const InputDecoration(
                              labelText: 'Start page',
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: TextField(
                            controller: endController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'End page',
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
                      labelText: 'PDF password (optional)',
                      suffixIcon: IconButton(
                        onPressed: () =>
                            setDialogState(() => obscure = !obscure),
                        icon: Icon(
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
                child: const Text('Cancel'),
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
                child: const Text('Split'),
              ),
            ],
          );
        },
      ),
    );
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
    final result = await showDialog<(String, String?, PdfLockOptions)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Lock PDF'),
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
                    labelText: 'User password *',
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setDialogState(() => obscureUser = !obscureUser),
                      icon: Icon(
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
                    labelText: 'Owner password (optional)',
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setDialogState(() => obscureOwner = !obscureOwner),
                      icon: Icon(
                        obscureOwner
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Allow printing'),
                  value: allowPrinting,
                  onChanged: (value) =>
                      setDialogState(() => allowPrinting = value ?? false),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Allow copying'),
                  value: allowCopying,
                  onChanged: (value) =>
                      setDialogState(() => allowCopying = value ?? false),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Allow content editing'),
                  value: allowEditing,
                  onChanged: (value) =>
                      setDialogState(() => allowEditing = value ?? false),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Allow annotations'),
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
              child: const Text('Cancel'),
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
              child: const Text('Lock'),
            ),
          ],
        ),
      ),
    );
    userController.dispose();
    ownerController.dispose();
    return result;
  }

  Future<String?> _promptPassword({
    required bool locking,
    required String title,
    required bool allowEmpty,
  }) async {
    final controller = TextEditingController();
    var obscure = true;
    final password = await showDialog<String>(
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
                hintText: 'Password',
                suffixIcon: IconButton(
                  tooltip: obscure ? 'Show password' : 'Hide password',
                  onPressed: () => setDialogState(() => obscure = !obscure),
                  icon: Icon(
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
                child: const Text('Cancel'),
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
    controller.dispose();
    return password;
  }

  Future<void> _pickExternal() async {
    try {
      await const ToolFilePicker().pickFromDevice(_pickerSpec);
      await _load();
    } catch (error) {
      if (mounted) _showMessage('Could not add file: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedCount = _selected.length;
    return Scaffold(
      appBar: AppBar(title: Text(widget.args.label)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
          ? const AppEmptyState(
              icon: Icons.folder_open_outlined,
              title: 'No matching local files',
              message: 'Import or create a supported file, then try again.',
            )
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                TextField(
                  decoration: InputDecoration(
                    hintText: AppLocalizations.of(context).search,
                    prefixIcon: const Icon(Icons.search),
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
                        onPressed: _busy ? null : _pickExternal,
                        icon: const Icon(Icons.cloud_upload_outlined),
                        label: const Text('Add from device or iCloud'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    DropdownButton<String>(
                      value: _sort,
                      items: const [
                        DropdownMenuItem(
                          value: 'Recent',
                          child: Text('Recent'),
                        ),
                        DropdownMenuItem(value: 'Name', child: Text('Name')),
                        DropdownMenuItem(value: 'Size', child: Text('Size')),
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
                      ? 'Select two or more PDF files.'
                      : 'Select a local file to continue.',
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
                              onChanged: (_) => _select(item),
                            )
                          : Icon(
                              _selected.contains(item.id)
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_unchecked,
                              color: _selected.contains(item.id)
                                  ? Theme.of(context).colorScheme.primary
                                  : null,
                            ),
                      onTap: () => _select(item),
                    ),
                  ),
                const SizedBox(height: AppSpacing.md),
                FilledButton.icon(
                  onPressed: _busy
                      ? () => setState(() => _cancelRequested = true)
                      : _selected.isEmpty
                      ? null
                      : _execute,
                  icon: _busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.play_arrow_outlined),
                  label: Text(
                    _busy
                        ? (_progressLabel ?? 'Cancel')
                        : _multiSelect
                        ? 'Continue with $selectedCount files'
                        : 'Continue',
                  ),
                ),
              ],
            ),
    );
  }
}

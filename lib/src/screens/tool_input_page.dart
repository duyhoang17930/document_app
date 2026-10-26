part of 'app_pages.dart';

class ToolInputPage extends StatefulWidget {
  const ToolInputPage({
    required this.args,
    this.wordPdf = const WordPdfService(),
    this.wordPdfPublisher = const WordPdfPublisher(),
    this.pdfWord = const PdfWordService(),
    this.pdfWordPublisher = const PdfWordPublisher(),
    super.key,
  });

  final ToolInputArgs args;
  final WordPdfService wordPdf;
  final WordPdfPublisher wordPdfPublisher;
  final PdfWordService pdfWord;
  final PdfWordPublisher pdfWordPublisher;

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
  int? _progressCompleted, _progressTotal;
  WordPdfDialogSession<FileItem>? _wordPdfDialog;
  PdfWordTask<PdfWordPublished>? _pdfWordTask;
  String? _progressLabel;

  bool get _multiSelect => _contract.multiple;

  @override
  void initState() {
    super.initState();
    LocalDocumentLibrary.instance.addListener(_onLibraryChanged);
    final initial = widget.args.initialFile;
    if (initial != null && _accepts(initial)) _selected.add(initial.id);
    _load();
  }

  void _onLibraryChanged() {
    if (mounted) unawaited(_load());
  }

  @override
  void dispose() {
    LocalDocumentLibrary.instance.removeListener(_onLibraryChanged);
    _wordPdfDialog?.dispose();
    _pdfWordTask?.dispose();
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
        _showMessage(
          AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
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

  Future<void> _selectAndContinue(FileItem item) async {
    if (_busy) return;
    _select(item);
    if (!_multiSelect && mounted) {
      await Future<void>.delayed(Duration.zero);
      if (mounted) await _execute();
    }
  }

  Future<void> _execute() async {
    if (_busy || _selected.isEmpty) return;
    final items = [
      for (final id in _selected) ..._available.where((item) => item.id == id),
    ];
    if (!_contract.acceptsSelection(items)) return;
    final l = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _cancelRequested = false;
      _progressCompleted = null;
      _progressTotal = null;
      _progressLabel = l.wordPdfPreparing;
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
            title: l.unlockPdf,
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
          await _convertSelectedPdfToWord(source);
          return;
        case 'pdfToImage':
          final source = items.single;
          final password = await _pdfPassword(source, tool);
          if (password == null) return;
          final batch = await tool.pdfToImageFiles(
            source,
            password: password,
            onProgress: _updateProgress,
            isCancelled: () => _cancelRequested,
          );
          final outputs = [
            for (final page in batch.pages)
              ToolOutputPart.staged(
                stagedFile: page.file,
                type: DocumentFileType.image,
                name:
                    '${_withoutExtension(source.name)}-page-${page.pageNumber}.png',
              ),
          ];
          await _showOutput(
            outputs.first,
            more: outputs.skip(1).toList(),
            cleanup: batch.dispose,
          );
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
          final splitOptions = await _promptSplitOptions(
            passwordRequired: await tool.needsPdfPassword(source),
          );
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
          if (!mounted) return;
          await WordPrintSheet.show(
            context,
            pdf: bytes,
            name: source.name,
            service: const WordPrintService(),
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
          final embedded =
              source.type == DocumentFileType.pdf && password.isEmpty
              ? await ocrService.extractEmbeddedPdfText(sourceBytes)
              : null;
          if (_cancelRequested || !mounted) throw const OcrCancelled();
          final pages = embedded == null
              ? source.type == DocumentFileType.pdf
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
                      ]
              : const <OcrImagePage>[];
          if (mounted) {
            await context.push(
              '/ocr-review',
              extra: OcrReviewArgs(
                pages: pages,
                baseName: _withoutExtension(source.name),
                initialResults: embedded?.pages ?? const [],
                sourcePdfBytes: embedded == null ? null : sourceBytes,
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
      if (mounted && !_cancelRequested) {
        _showMessage(AppLocalizations.of(context).wordPdfCancelled);
      }
    } on OcrCancelled {
      // Cancellation is expected and must not publish partial OCR output.
    } on PdfToolFailure catch (error) {
      if (mounted) {
        _showMessage(error.message, kind: AppAnnouncementKind.error);
      }
    } catch (_) {
      if (mounted) {
        _showMessage(
          AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progressCompleted = null;
          _progressTotal = null;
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
    Future<void> Function()? cleanup,
  }) async {
    if (!mounted) {
      await cleanup?.call();
      return;
    }
    final draft = ToolOutputDraft(
      primary: primary,
      more: more,
      conversion: const {
        'imageToPdf',
        'excelToPdf',
        'pptToPdf',
        'pdfToImage',
      }.contains(widget.args.action),
      cleanup: cleanup,
    );
    try {
      await context.push('/tool-preview', extra: draft);
    } finally {
      await draft.dispose();
    }
  }

  bool get _showConversionProgress =>
      _busy &&
      const {
        'imageToPdf',
        'excelToPdf',
        'pptToPdf',
        'pdfToImage',
        'ocr',
      }.contains(widget.args.action);

  void _cancelConversion() {
    if (!mounted || _cancelRequested) return;
    setState(() => _cancelRequested = true);
  }

  void _updateProgress(int completed, int total) {
    if (!mounted) return;
    setState(() {
      _progressCompleted = completed;
      _progressTotal = total > 0 ? total : null;
      _progressLabel = total > 0
          ? 'Processing $completed of $total…'
          : 'Processing…';
    });
  }

  Future<List<FileItem>?> _chooseMergeOrder(List<FileItem> items) async {
    final ordered = List<FileItem>.from(items);
    return showDialog<List<FileItem>>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AppDialog(
              title: Text(AppLocalizations.of(context).uiArrangeMergeOrder),
              content: SizedBox(
                width: 420,
                height: 320,
                child: ReorderableListView.builder(
                  itemCount: ordered.length,
                  // ignore: deprecated_member_use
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

  Future<(int?, int?, String)?> _promptSplitOptions({
    required bool passwordRequired,
  }) async {
    final startController = TextEditingController();
    final endController = TextEditingController();
    final passwordController = TextEditingController();
    var everyPage = true;
    var obscure = true;
    String? error;
    final dialogRoute = DialogRoute<(int?, int?, String)>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final l = AppLocalizations.of(context);
          return AppDialog(
            title: Text(l.splitPdf),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.uiCreateOnePDFPerPage),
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
                              labelText: l.uiStartPage,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: TextField(
                            controller: endController,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(labelText: l.uiEndPage),
                          ),
                        ),
                      ],
                    ),
                  if (passwordRequired)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.sm),
                      child: TextField(
                        controller: passwordController,
                        obscureText: obscure,
                        decoration: InputDecoration(
                          labelText: l.pdfPassword,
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
                child: Text(l.cancel),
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
                child: Text(l.uiSplit),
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

  void _showMessage(
    String message, {
    AppAnnouncementKind kind = AppAnnouncementKind.info,
  }) {
    AppAnnouncementBar.show(context, message: message, kind: kind);
  }

  Future<(String, String?, PdfLockOptions)?> _promptLockCredentials() async {
    final dialogRoute = DialogRoute<(String, String?, PdfLockOptions)>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      barrierColor: Colors.black.withValues(alpha: .5),
      builder: (dialogContext) {
        final l = AppLocalizations.of(dialogContext);
        return AppPasswordDialog(
          title: l.lockPdf,
          hintText: l.uiPassword,
          cancelLabel: l.cancel,
          submitLabel: l.done,
          onCancel: () => Navigator.pop(dialogContext),
          onSubmit: (password) => Navigator.pop(dialogContext, (
            password.trim(),
            null,
            const PdfLockOptions(),
          )),
        );
      },
    );
    final result = await Navigator.of(context).push(dialogRoute);
    await dialogRoute.completed;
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
    final l = AppLocalizations.of(context);
    final dialogRoute = DialogRoute<String>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      barrierColor: Colors.black.withValues(alpha: .5),
      builder: (dialogContext) => AppPasswordDialog(
        title: title,
        hintText: l.uiPassword,
        cancelLabel: l.cancel,
        submitLabel: locking ? l.done : l.uiContinue,
        allowEmpty: allowEmpty,
        onCancel: () => Navigator.pop(dialogContext),
        onSubmit: (password) => Navigator.pop(dialogContext, password),
      ),
    );
    final password = await Navigator.of(context).push(dialogRoute);
    await dialogRoute.completed;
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
      if (mounted) {
        _showMessage(
          AppLocalizations.of(context).importFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _cycleSort() {
    setState(() {
      _sort = switch (_sort) {
        'Recent' => 'Name',
        'Name' => 'Size',
        _ => 'Recent',
      };
    });
    _load();
  }

  String _toolPickerAppLabel(BuildContext context) =>
      Localizations.localeOf(context).languageCode == 'vi'
      ? 'Từ ứng dụng này'
      : 'From this app';

  String _toolPickerCountLabel(BuildContext context, int count) {
    if (Localizations.localeOf(context).languageCode == 'vi') {
      return '$count tệp';
    }
    return '$count ${count == 1 ? 'file' : 'files'}';
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    if (_showConversionProgress) {
      final selected = _available
          .where((item) => _selected.contains(item.id))
          .toList();
      final asset = switch (widget.args.action) {
        'imageToPdf' => 'images_to_pdf.png',
        'excelToPdf' => 'excel_to_pdf.png',
        'pptToPdf' => 'ppt_to_pdf.png',
        _ => 'pdf_to_image.png',
      };
      return ToolConversionProgressPage(
        title: widget.args.label,
        fileName: selected.length == 1
            ? selected.single.name
            : '${selected.length} files',
        asset: 'assets/icons/word_office_transparent/$asset',
        progressLabel: _cancelRequested
            ? l.wordPdfCancelPending
            : _progressLabel ?? l.wordPdfPreparing,
        completed: _progressCompleted,
        total: _progressTotal,
        cancelling: _cancelRequested,
        onCancel: _cancelConversion,
        strings: l,
      );
    }
    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            _LibraryPickerHeader(
              title: l.chooseFile,
              onClose: () {
                _cancelRequested = true;
                context.pop();
              },
              compact: true,
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                      children: [
                        if (_loadFailed)
                          AppEmptyState(
                            icon: Icons.error_outline,
                            title: l.actionFailed,
                            message: l.retry,
                            action: TextButton(
                              onPressed: _load,
                              child: Text(l.retry),
                            ),
                          ),
                        _LibraryPickerSearch(
                          hintText: l.search,
                          onChanged: (value) {
                            _query = value;
                            _load();
                          },
                          compact: true,
                        ),
                        const SizedBox(height: 14),
                        _LibraryPickerImportCard(
                          title: l.addFromICloud,
                          subtitle: l.browseICloudFiles,
                          onTap: _busy || _picking ? null : _pickExternal,
                          compact: true,
                        ),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _toolPickerAppLabel(context),
                                style: TextStyle(
                                  fontFamily: AppTypography.displayFamily,
                                  fontFamilyFallback:
                                      AppTypography.fallbackFamilies,
                                  color: scheme.onSurface,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Text(
                              _toolPickerCountLabel(context, _available.length),
                              style: TextStyle(
                                fontFamily: AppTypography.textFamily,
                                fontFamilyFallback:
                                    AppTypography.fallbackFamilies,
                                color: scheme.onSurfaceVariant,
                                fontSize: 13,
                              ),
                            ),
                            IconButton(
                              tooltip: _sort,
                              onPressed: _cycleSort,
                              visualDensity: VisualDensity.compact,
                              icon: Icon(
                                Icons.sort_rounded,
                                size: 21,
                                color: scheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                        if (_items.isEmpty && !_loadFailed)
                          AppEmptyState(
                            icon: Icons.folder_open_outlined,
                            title: l.noFiles,
                            message: l.search,
                          )
                        else
                          for (final item in _items)
                            _LibraryPickerFileRow(
                              item: item,
                              selected: _selected.contains(item.id),
                              compact: true,
                              onTap: _busy
                                  ? () {}
                                  : () => _selectAndContinue(item),
                            ),
                      ],
                    ),
            ),
            if (_multiSelect)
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
                    icon: _busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const AppIconifyMaterial(
                            Icons.arrow_forward_rounded,
                            color: Colors.white,
                          ),
                    label: Text(
                      _busy
                          ? '${_progressLabel ?? l.wordPdfPreparing} • ${l.uiCancelProcessing}'
                          : l.uiContinue,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

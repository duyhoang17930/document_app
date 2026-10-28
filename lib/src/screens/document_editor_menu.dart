part of 'non_word_document_editor_page.dart';

extension _EditorMenu on _NonWordDocumentEditorPageState {
  Future<void> _showEditorMenu() async {
    if (_saving) return;
    late final String? action;
    if (_isOffice) {
      action = await OfficeMoreMenu.show(
        context,
        assetRoot: _officeAssetRoot,
        canSave: _save != null,
        canShare:
            _spreadsheetDocument != null ||
            _presentationDocument != null ||
            _pdfSource != null,
        canConvert: widget.item.type != DocumentFileType.pdf,
      );
    } else {
      action = await _showStandardEditorMenu();
    }
    if (!mounted || action == null) return;
    switch (action) {
      case 'save':
        await _saveDocument();
      case 'saveToApp':
        await _saveDocument();
      case 'saveAs':
        await _saveAs();
      case 'convert':
        await _convertToPdf();
      case 'page':
        if (widget.item.type == DocumentFileType.xlsx) {
          await _goToExcelPage();
        } else if (widget.item.type == DocumentFileType.pptx) {
          await _goToPresentationPage();
        } else {
          await _goToPage();
        }
      case 'print':
        if (_isOffice) {
          await _printOfficeDocument();
        } else {
          await _printDocument();
        }
      case 'share':
        if (widget.item.type == DocumentFileType.pdf) {
          await _sharePdf();
        } else if (await _saveDocument() && mounted) {
          final bytes = await _readStoredDocument();
          if (mounted) {
            await DocumentHandoff.share(context, bytes, widget.item.name);
          }
        }
      case 'info':
        await _showDocumentDetails();
      case 'delete':
        await _deleteDocument();
    }
  }

  Future<String?> _showStandardEditorMenu() {
    final l = AppLocalizations.of(context);
    return showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.8,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              _menuItem(
                l.save,
                Icons.save_outlined,
                'save',
                assetPath: _officeMenuAsset('save'),
              ),
              _menuItem(
                l.saveAs,
                Icons.save_alt_outlined,
                'saveAs',
                assetPath: _officeMenuAsset('saveAs'),
              ),
              _menuItem(
                'Convert to PDF',
                Icons.picture_as_pdf_outlined,
                'convert',
                assetPath: _officeMenuAsset('convert'),
              ),
              _menuItem(
                l.goToPage,
                Icons.find_in_page_outlined,
                'page',
                assetPath: _officeMenuAsset('page'),
              ),
              _menuItem(
                l.printTool,
                Icons.print_outlined,
                'print',
                assetPath: _officeMenuAsset('print'),
              ),
              _menuItem(
                l.shareTool,
                Icons.ios_share_outlined,
                'share',
                assetPath: _officeMenuAsset('share'),
              ),
              _menuItem(
                l.fileInfo,
                Icons.info_outline,
                'info',
                assetPath: _officeMenuAsset('info'),
              ),
              _menuItem(
                l.delete,
                Icons.delete_outline,
                'delete',
                assetPath: _officeMenuAsset('delete'),
                destructive: true,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showExcelSheetPicker() async {
    final document = _spreadsheetDocument;
    if (document == null) return;
    final selectedPart = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final sheet in document.sheets)
              ListTile(
                leading: AppIconifyMaterial(
                  Icons.grid_on_rounded,
                  assetPath: ExcelEditorAssets.toolbar('formula-fx'),
                  assetColor: document.sheetPart == sheet.part
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
                title: Text(sheet.name),
                selected: document.sheetPart == sheet.part,
                trailing: document.sheetPart == sheet.part
                    ? Icon(
                        Icons.check_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.pop(context, sheet.part),
              ),
          ],
        ),
      ),
    );
    if (!mounted || selectedPart == null) return;
    _spreadsheetSession?.commit();
    _spreadsheetSession?.selectSheet(selectedPart);
    _selectedSpreadsheetCell = 'A1';
    _sheetStyleCacheKey = null;
    _refreshViewer();
  }

  Future<void> _shareOfficeDocument() async {
    if (widget.item.type == DocumentFileType.pdf) {
      await _sharePdf();
      return;
    }
    final path = _path;
    if (path == null || !await _saveDocument() || !mounted) return;
    try {
      final bytes = await _readStoredDocument();
      if (mounted) {
        await DocumentHandoff.share(context, bytes, widget.item.name);
      }
    } catch (_) {
      if (mounted) {
        _showCapability(
          AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    }
  }

  Widget _menuItem(
    String label,
    IconData icon,
    String value, {
    String? assetPath,
    bool destructive = false,
  }) {
    final enabled =
        !_saving &&
        switch (value) {
          'save' || 'saveAs' => _save != null,
          'page' || 'print' => _pdfSource != null,
          'share' =>
            _pdfSource != null ||
                _spreadsheetDocument != null ||
                _presentationDocument != null,
          'convert' =>
            _spreadsheetDocument != null ||
                _presentationDocument != null ||
                _wordDocument != null,
          _ => true,
        };
    return EditorMenuRow(
      label: label,
      icon: icon,
      assetPath: assetPath,
      destructive: destructive,
      disabledReason: AppLocalizations.of(context).unsupportedMessage,
      onTap: enabled ? () => Navigator.pop(context, value) : null,
    );
  }

  String? _officeMenuAsset(String value) => switch (widget.item.type) {
    DocumentFileType.pptx => PptxEditorAssets.menuFor(value),
    DocumentFileType.xlsx => ExcelEditorAssets.menuFor(value),
    _ => null,
  };

  Future<void> _saveAs() async {
    _spreadsheetSession?.commit();
    final name = await WordSaveAsDialog.show(
      context,
      documentName: widget.item.name,
    );
    final path = _path;
    final service = await _storageFiles();
    if (!mounted ||
        name == null ||
        name.isEmpty ||
        path == null ||
        service == null) {
      return;
    }
    try {
      _spreadsheetSession?.commit();
      final bytes =
          _pdfSource?.bytes ??
          _spreadsheetDocument?.snapshot() ??
          _presentationDocument?.snapshot().packageBytes ??
          _wordDocument?.package.encode();
      if (bytes == null) return;
      final extension = widget.item.type.extension;
      final outputName = name.toLowerCase().endsWith('.$extension')
          ? name
          : '$name.$extension';
      final item = await service.importBytes(bytes: bytes, name: outputName);
      await LocalDocumentLibrary.instance.repository.save(item);
      await LocalDocumentLibrary.instance.persistMetadata();
      if (mounted) {
        AppAnnouncementBar.show(
          context,
          message: AppLocalizations.of(context).uiSavedCopy,
          kind: AppAnnouncementKind.success,
        );
      }
    } catch (_) {
      if (mounted) {
        _showCapability(
          AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    }
  }

  Future<void> _printDocument() async {
    final path = _path;
    if (path == null || widget.item.type != DocumentFileType.pdf) {
      _showCapability(AppLocalizations.of(context).unsupportedMessage);
      return;
    }
    try {
      var bytes = _pdfSource?.bytes ?? await _readStoredDocument();
      final password = _pdfSource?.password ?? '';
      if (password.isNotEmpty) {
        bytes = await const OfflineDocumentToolService().unlockPdfBytes(
          bytes,
          password: password,
        );
      }
      if (!mounted) return;
      await WordPrintSheet.show(
        context,
        preparePdf: () async => bytes,
        name: widget.item.name,
        service: const WordPrintService(),
      );
    } catch (_) {
      if (mounted) {
        _showCapability(
          AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    }
  }

  Future<Uint8List> _readStoredDocument() async {
    final files = await _storageFiles();
    if (files == null) throw const PermissionFailure();
    return Uint8List.fromList(await files.read(widget.item));
  }

  Future<void> _convertToPdf() async {
    if (widget.item.type == DocumentFileType.pdf) {
      _showCapability(AppLocalizations.of(context).unsupportedMessage);
      return;
    }
    if (widget.item.type != DocumentFileType.docx &&
        widget.item.type != DocumentFileType.xlsx &&
        widget.item.type != DocumentFileType.pptx) {
      _showCapability(AppLocalizations.of(context).unsupportedMessage);
      return;
    }
    final service = await _storageFiles();
    if (!mounted) return;
    if (service == null) {
      _showCapability(AppLocalizations.of(context).editorStorageUnavailable);
      return;
    }
    try {
      if (!await _saveDocument()) return;
      if (!mounted) return;
      final layout = widget.item.type == DocumentFileType.xlsx
          ? await chooseSpreadsheetPdfLayout(context)
          : true;
      if (layout == null) return;
      final bytes = await const OfflineDocumentToolService().officeToPdf(
        widget.item,
        preserveSpreadsheetLayout: layout,
      );
      final result = await service.importBytes(
        bytes: bytes,
        name: '${widget.item.name.replaceFirst(RegExp(r'\.[^.]+$'), '')}.pdf',
      );
      await LocalDocumentLibrary.instance.repository.save(result);
      await LocalDocumentLibrary.instance.persistMetadata();
      if (mounted) context.push('/result', extra: result);
    } catch (_) {
      if (mounted) {
        _showCapability(
          AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    }
  }

  Future<void> _deleteDocument() async {
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (context) => AppDialog(
        title: Text(AppLocalizations.of(context).uiDeleteDocument),
        content: Text(AppLocalizations.of(context).deleteConfirmation),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(AppLocalizations.of(context).editorDelete),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _saving) return;
    final service = await _storageFiles();
    if (!mounted) return;
    if (service == null) {
      _showCapability(AppLocalizations.of(context).actionFailed);
      return;
    }
    _draftTimer?.cancel();
    _updateState(() => _saving = true);
    try {
      await _clearDraft();
      await service.delete(widget.item);
      DocumentThumbnailService.instance.invalidate(widget.item);
      await LocalDocumentLibrary.instance.repository.delete(widget.item.id);
      await LocalDocumentLibrary.instance.persistMetadata();
      if (mounted) {
        _updateState(() => _allowLeave = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _popOrHome();
        });
      }
    } catch (_) {
      if (mounted) {
        _updateState(() => _saving = false);
        _showCapability(
          AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
        _draftTimer = Timer.periodic(
          const Duration(seconds: 10),
          (_) => _persistDraft(),
        );
      }
    }
  }
}

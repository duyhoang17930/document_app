// ignore_for_file: invalid_use_of_protected_member

part of 'document_editor_page.dart';

extension _DocumentEditorWordToolbar on _DocumentEditorPageState {
  Widget _buildWordToolbar() {
    final epoch = _wordModeEpoch;
    return switch (_mode) {
      'Edit' || 'Paragraph' => WordEditToolbar(
        enabled: _canMutateWord,
        onSelectionMenuOpened: _leaseAction(
          epoch,
          () => _offlineWord?.preserveSelection(),
        ),
        onSelectionMenuClosed: () => _offlineWord?.clearPreservedSelection(),
        paragraphTools: _mode == 'Paragraph',
        fontFamilyKey: _wordFontFamilyKey,
        selectedFont: _offlineWord?.fontFamily.isNotEmpty == true
            ? _offlineWord!.fontFamily
            : _wordDocument?.fontFamily ?? _selectedFont,
        fontSize:
            _offlineWord?.fontSize ??
            _wordDocument?.fontSize.round() ??
            _fontSize,
        alignment:
            _offlineWord?.alignment ??
            _wordDocument?.alignment ??
            _wordAlignment,
        isBold: _offlineWord?.isBold ?? _wordDocument?.isBold ?? false,
        isItalic: _offlineWord?.isItalic ?? _wordDocument?.isItalic ?? false,
        isUnderlined:
            _offlineWord?.isUnderline ?? _wordDocument?.isUnderlined ?? false,
        isStrikethrough:
            _offlineWord?.isStrikethrough ??
            _wordDocument?.isStrikethrough ??
            false,
        isBulletList:
            _offlineWord?.isBulletList ?? _wordDocument?.isBulletList ?? false,
        isNumberedList:
            _offlineWord?.isOrderedList ??
            _wordDocument?.isNumberedList ??
            false,
        fontColor: _offlineWord != null
            ? _parseHexColor(_offlineWord!.fontColor, _fontColor)
            : _parseHexColor(_wordDocument?.fontColor ?? "000000", _fontColor),
        highlightColor: _offlineWord != null
            ? _parseHighlightColor(
                _offlineWord!.highlightColor,
                _highlightColor,
              )
            : wordHighlightColor(_wordDocument?.highlightColor) ??
                  Colors.transparent,
        onFontFamilyTap: _leaseAction(epoch, _showFontFamilySheet),
        onFontSizeChanged: _leaseValue<int>(epoch, (newSize) {
          setState(() => _fontSize = newSize);
          if (_offlineWord != null) {
            _offlineWord!.setFontSize(newSize);
          } else if (_wordDocument != null) {
            _editWord(() => _wordDocument!.setFontSize(newSize.toDouble()));
          }
        }),
        onAlignmentChanged: _leaseValue<String>(epoch, (newAlign) {
          setState(() {
            _wordAlignment = newAlign;
            if (_offlineWord != null) {
              _offlineWord!.alignment = newAlign;
            }
          });
          if (_offlineWord != null) {
            _offlineWord!.setAlignment(newAlign);
          } else if (_wordDocument != null) {
            _editWord(() => _wordDocument!.setAlignment(newAlign));
          }
        }),
        onToggleBold: _leaseAction(epoch, () {
          if (_offlineWord != null) {
            _offlineWord!.toggleBold();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleBold);
          }
        }),
        onToggleItalic: _leaseAction(epoch, () {
          if (_offlineWord != null) {
            _offlineWord!.toggleItalic();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleItalic);
          }
        }),
        onToggleUnderline: _leaseAction(epoch, () {
          if (_offlineWord != null) {
            _offlineWord!.toggleUnderline();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleUnderline);
          }
        }),
        onToggleStrikethrough: _leaseAction(epoch, () {
          if (_offlineWord != null) {
            _offlineWord!.toggleStrikethrough();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleStrikethrough);
          }
        }),
        onFontColorTap: _leaseAction(epoch, _showFontColorSheet),
        onHighlightColorTap: _leaseAction(epoch, _showHighlightColorSheet),
        onCut: _leaseAction(epoch, _handleWordCut),
        onPaste: _leaseAction(epoch, _handleWordPaste),
        onCopy: _leaseAction(epoch, _handleWordCopy),
        onDelete: _leaseAction(epoch, _handleWordDelete),
        onBulletList: _leaseAction(epoch, () {
          if (_offlineWord != null) {
            _offlineWord!.toggleBulletList();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleBulletList);
          }
        }),
        onNumberedList: _leaseAction(epoch, () {
          if (_offlineWord != null) {
            _offlineWord!.toggleNumberedList();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleNumberedList);
          }
        }),
        onIndentDecrease: _leaseAction(epoch, () {
          if (_offlineWord != null) {
            _offlineWord!.decreaseIndent();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.decreaseIndent);
          }
        }),
        onIndentIncrease: _leaseAction(epoch, () {
          if (_offlineWord != null) {
            _offlineWord!.increaseIndent();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.increaseIndent);
          }
        }),
      ),
      'Insert' => WordInsertToolbar(
        enabled:
            !_wordMediaBusy &&
            !_capturingWord &&
            !_loading &&
            (_offlineWord?.ready ?? true),
        hasSelectedImage:
            _offlineWord?.hasSelectedImage ??
            (_wordDocument?.selectedImage != null),
        isInTable: _offlineWord?.isInTable ?? _wordDocument?.isInTable ?? false,
        onInsertPageBreak: _leaseAction(epoch, _handleInsertPageBreak),
        onInsertImage: _leaseAction(epoch, _handleInsertImage),
        onInsertCamera: _leaseOptional(
          epoch,
          (Platform.isAndroid || Platform.isIOS)
              ? () => _runWordMedia(() => _wordMedia.image(camera: true))
              : null,
        ),
        onReplaceImage: _leaseAction(
          epoch,
          () => _runWordMedia(() => _wordMedia.image(replace: true)),
        ),
        onResizeImage: _leaseAction(
          epoch,
          () => _runWordMedia(_wordMedia.resizeImage),
        ),
        onInsertTable: _leaseAction(
          epoch,
          () => _runWordMedia(_wordMedia.insertTable),
        ),
        onTableAction: _leaseValue<String>(
          epoch,
          (action) => _runWordMedia(() => _wordMedia.tableAction(action)),
        ),
        onTableMenuOpened: _leaseAction(
          epoch,
          () => _offlineWord?.preserveSelection(),
        ),
        onTableMenuCancelled: _leaseAction(
          epoch,
          () => _offlineWord?.clearPreservedSelection(),
        ),
      ),
      'Draw' => WordDrawToolbar(
        onInsert: _leaseOptional(
          epoch,
          _drawingModel.strokes.isEmpty ? null : _insertDrawingObjects,
        ),
        isDrawingEnabled: _isDrawingEnabled,
        drawColor: _drawColor,
        strokeWidth: _strokeWidth,
        onToggleDraw: _leaseAction(
          epoch,
          () => setState(() => _isDrawingEnabled = !_isDrawingEnabled),
        ),
        onColorTap: _leaseAction(epoch, _showDrawColorSheet),
        onThicknessTap: _leaseAction(epoch, _showStrokeThicknessSheet),
        onDelete: _drawingModel.selected == null
            ? null
            : _leaseAction(epoch, () {
                _drawingModel.deleteSelected();
                _commitDrawing();
              }),
        onClear: _drawingModel.strokes.isEmpty
            ? null
            : _leaseAction(epoch, () {
                setState(() {
                  _drawingModel.clear();
                  _drawingHistory.commit();
                });
              }),
      ),
      'Review' => WordReviewToolbar(
        markupMode: _review.markupMode,
        onMarkupMode: _offlineWord == null
            ? null
            : _leaseValue<String>(
                epoch,
                (mode) => _runReview('markupMode', {'mode': mode}),
              ),
        hasSelection: _review.changes.any(
          (e) => e.id == _review.activeChangeId,
        ),
        hasChanges: _review.changes.isNotEmpty,
        hasComments: _review.comments.isNotEmpty,
        onPreviousChange: _leaseAction(epoch, () => _navigateChange(-1)),
        onNextChange: _leaseAction(epoch, () => _navigateChange(1)),
        onAcceptAll: _leaseAction(epoch, () => _runReview('acceptAll')),
        onRejectAll: _leaseAction(epoch, () => _runReview('rejectAll')),
        trackChanges: _review.tracking,
        showChanges: _review.showChanges,
        onToggleTrackChanges: _leaseAction(
          epoch,
          () => _runReview('tracking', {'enabled': !_review.tracking}),
        ),
        onToggleShowChanges: _leaseAction(
          epoch,
          () => _runReview('showChanges', {'enabled': !_review.showChanges}),
        ),
        onAccept: _leaseAction(epoch, () => _decideReview(true)),
        onReject: _leaseAction(epoch, () => _decideReview(false)),
        onComment: _leaseAction(epoch, _handleAddComment),
        onPrevious: _leaseAction(epoch, () => _navigateComment(-1)),
        onNext: _leaseAction(epoch, () => _navigateComment(1)),
        onAuthor: _leaseAction(epoch, _handleAuthorInfo),
      ),
      _ => const SizedBox.shrink(),
    };
  }

  Future<void> _showFontFamilySheet() async {
    if (!_canMutateWord || _fontSheetOpen) return;
    _fontSheetOpen = true;
    final epoch = _wordModeEpoch;
    try {
      await _offlineWord?.preserveSelection();
      if (!mounted) return;
      // Request native IME control before blur/unfocus starts its default
      // closing animation. Both entry paths then share the same sheet motion.
      await hideWordKeyboardImmediately();
      if (!mounted) return;
      FocusManager.instance.primaryFocus?.unfocus();
      // Let actual keyboard insets gate the sheet, without waiting for the
      // WebView bridge acknowledgement after the keyboard has already closed.
      unawaited(
        _offlineWord?.dismissKeyboard().catchError((Object _) {
          // The platform hide below still runs if the WebView is unavailable.
        }),
      );
      await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      if (!mounted) return;
      final keyboardHidden = Completer<void>();
      _fontKeyboardHidden = keyboardHidden;
      _checkFontKeyboardHidden();
      await keyboardHidden.future;
      _fontKeyboardHidden = null;
      if (!mounted || !_canMutateWord || epoch != _wordModeEpoch) return;
      final font = await showWordFontMenu(
        context,
        selectedFont:
            _offlineWord?.fontFamily ??
            _wordDocument?.fontFamily ??
            _selectedFont,
      );
      if (!mounted ||
          !_canMutateWord ||
          epoch != _wordModeEpoch ||
          font == null) {
        return;
      }
      setState(() => _selectedFont = font);
      if (_offlineWord != null) {
        _offlineWord!.setFontFamily(font);
      } else if (_wordDocument != null) {
        _editWord(() => _wordDocument!.setFontFamily(font));
      }
      await Future.wait<void>([
        SystemChannels.textInput.invokeMethod<void>('TextInput.hide'),
        if (_offlineWord != null) _offlineWord!.dismissKeyboard(),
      ]);
    } finally {
      _fontSheetOpen = false;
      _offlineWord?.clearPreservedSelection();
    }
  }

  Future<void> _hideKeyboard() async {
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    FocusScope.of(context).unfocus();
    await Future.wait<void>([
      hideWordKeyboardAnimated(durationMs: 100),
      if (_offlineWord != null) _offlineWord!.dismissKeyboard(),
    ]);
  }

  Future<void> _showFontColorSheet() async {
    if (!_canMutateWord) return;
    final epoch = _wordModeEpoch;
    final hadKeyboard = MediaQuery.of(context).viewInsets.bottom > 0;

    // 1. Preserve selection FIRST while WebView still has focus
    await _offlineWord?.preserveSelection();
    if (!mounted) return;

    // 2. Hide software keyboard immediately and wait ~0.1s if keyboard was open
    await _hideKeyboard();
    if (hadKeyboard) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }

    if (!mounted || !_canMutateWord || epoch != _wordModeEpoch) return;

    final currentColor = _offlineWord != null
        ? _parseHexColor(_offlineWord!.fontColor, _fontColor)
        : _parseHexColor(_wordDocument?.fontColor ?? '000000', _fontColor);

    await showWordFontColorSheet(
      context,
      currentColor: currentColor,
      onColorChanged: (color) {
        if (!_canMutateWord || epoch != _wordModeEpoch) return;
        final hex = editorColorHex(color);
        setState(() => _fontColor = color);
        if (_offlineWord != null) {
          _offlineWord!.setFontColor(hex);
        } else if (_wordDocument != null) {
          _editWord(() => _wordDocument!.setFontColor(hex));
        }
      },
    );
  }

  Future<void> _showHighlightColorSheet() async {
    if (!_canMutateWord) return;
    final epoch = _wordModeEpoch;
    final hadKeyboard = MediaQuery.of(context).viewInsets.bottom > 0;

    // 1. Preserve selection FIRST while WebView still has focus
    await _offlineWord?.preserveSelection();
    if (!mounted) return;

    // 2. Hide software keyboard immediately and wait ~0.1s if keyboard was open
    await _hideKeyboard();
    if (hadKeyboard) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }

    if (!mounted || !_canMutateWord || epoch != _wordModeEpoch) return;

    final currentColor = _offlineWord != null
        ? _parseHighlightColor(_offlineWord!.highlightColor, _highlightColor)
        : (wordHighlightColor(_wordDocument?.highlightColor) ??
              _highlightColor);

    await showWordHighlightColorSheet(
      context,
      currentColor: currentColor,
      onColorChanged: (color) {
        if (!_canMutateWord || epoch != _wordModeEpoch) return;
        final value = _colorToHighlightName(color);
        setState(() => _highlightColor = color);
        if (_offlineWord != null) {
          _offlineWord!.setHighlightColor(
            color == Colors.transparent ? '' : editorColorHex(color),
          );
        } else if (_wordDocument != null) {
          _editWord(() => _wordDocument!.setHighlightColor(value));
        }
      },
    );
  }

  String _colorToHighlightName(Color color) {
    if (color == Colors.transparent) return 'none';
    return switch (color.toARGB32()) {
      0xFFFFFF00 => 'yellow',
      0xFF00FF00 => 'green',
      0xFF00FFFF => 'cyan',
      0xFFFF00FF => 'magenta',
      0xFF808000 => 'darkYellow',
      0xFFFF0000 => 'red',
      0xFF0000FF => 'blue',
      0xFF008000 => 'darkGreen',
      0xFF800000 => 'darkRed',
      0xFF000080 => 'darkBlue',
      0xFF008080 => 'darkCyan',
      0xFF800080 => 'darkMagenta',
      0xFF808080 => 'darkGray',
      0xFFC0C0C0 => 'lightGray',
      0xFF000000 => 'black',
      _ => 'none',
    };
  }

  void _showDrawColorSheet() => _showDrawSettingsSheet();
  void _showStrokeThicknessSheet() => _showDrawSettingsSheet();

  void _showDrawSettingsSheet() {
    if (!_canMutateWord) return;
    final epoch = _wordModeEpoch;
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(_offlineWord?.dismissKeyboard());
    showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      isScrollControlled: true,
      backgroundColor: Colors.white,
      barrierColor: Colors.black.withValues(alpha: .14),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      clipBehavior: Clip.antiAlias,
      builder: (context) => wordPopupContent(
        context,
        (_) => WordDrawSettings(
          color: _drawColor,
          width: _strokeWidth,
          onColor: (color) {
            if (_canMutateWord && epoch == _wordModeEpoch) {
              setState(() => _drawColor = color);
            }
          },
          onWidth: (width) {
            if (_canMutateWord && epoch == _wordModeEpoch) {
              setState(() => _strokeWidth = width);
            }
          },
        ),
      ),
    );
  }
}

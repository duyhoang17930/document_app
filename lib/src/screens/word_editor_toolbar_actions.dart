part of 'document_editor_page.dart';

extension _WordToolbarActions on _DocumentEditorPageState {
  List<String> get _modes => switch (widget.item.type) {
    DocumentFileType.pdf => const [
      'Annotate',
      'Review',
      'Sign',
      'Insert',
      'Draw',
    ],
    DocumentFileType.docx => const ['Edit', 'Insert', 'Draw', 'Review'],
    DocumentFileType.xlsx => const ['Edit', 'Formula', 'Insert', 'Format'],
    DocumentFileType.pptx => const ['Edit', 'Insert', 'Format'],
    _ => const ['Preview'],
  };

  String _modeLabel(String m) => WordLocalizations.of(context).wordMode(m);

  void _changeWordMode(String mode) {
    _setEditorState(() {
      _mode = mode;
      if (mode == 'Draw') _isDrawingEnabled = true;
    });
    if (mode == 'Draw') {
      FocusManager.instance.primaryFocus?.unfocus();
      unawaited(_hideWordKeyboard());
    }
  }

  Future<void> _hideWordKeyboard() async {
    try {
      // WebView owns its own text focus. Let its normal blur handling commit
      // pending input rather than synthesizing IME events or reloading it.
      await _offlineWord?.dismissKeyboard();
    } catch (_) {
      // Still dismiss the platform keyboard if the WebView is unavailable.
    }
    if (!mounted || _mode != 'Draw') return;
    await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
  }

  void _showModeSelectionSheet() {
    showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.symmetric(vertical: 8),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            for (final m in _modes)
              ListTile(
                leading: AppIconifyMaterial(
                  WordAppBar.modeIcon(m),
                  color: _mode == m ? const Color(0xFF1B5EBE) : Colors.black87,
                ),
                title: Text(
                  _modeLabel(m),
                  style: TextStyle(
                    fontWeight: _mode == m
                        ? FontWeight.bold
                        : FontWeight.normal,
                    color: _mode == m
                        ? const Color(0xFF1B5EBE)
                        : Colors.black87,
                  ),
                ),
                trailing: _mode == m
                    ? const AppIconifyMaterial(
                        Icons.check,
                        color: Color(0xFF1B5EBE),
                      )
                    : null,
                onTap: () {
                  Navigator.pop(context);
                  _changeWordMode(m);
                },
              ),
          ],
        ),
      ),
    );
  }

  Color _parseHexColor(String hex, Color fallback) {
    try {
      final clean = hex.replaceAll('#', '').trim();
      if (clean.length == 6) {
        return Color(int.parse('FF$clean', radix: 16));
      } else if (clean.length == 8) {
        return Color(int.parse(clean, radix: 16));
      }
    } catch (_) {}
    return fallback;
  }

  Color _parseHighlightColor(String color, Color fallback) {
    if (color.isEmpty || color == 'none') return Colors.transparent;
    if (color.startsWith('#')) return _parseHexColor(color, fallback);
    return wordHighlightColor(color) ?? fallback;
  }

  Future<void> _handleWordCut() async {
    if (_offlineWord != null) {
      final text = await _offlineWord!.selectionText();
      if (text.isEmpty) return;
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) _offlineWord?.deleteSelection();
    } else if (_wordDocument != null) {
      final text = _wordDocument!.selectedText;
      if (text.isEmpty) return;
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) _editWord(() => _wordDocument!.replaceSelection(''));
    }
  }

  Future<void> _handleWordCopy() async {
    final text = _offlineWord != null
        ? await _offlineWord!.selectionText()
        : _wordDocument?.selectedText ?? '';
    if (text.isNotEmpty) await Clipboard.setData(ClipboardData(text: text));
  }

  Future<void> _handleWordPaste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (!mounted || text == null || text.isEmpty) return;
    if (_offlineWord != null) {
      _offlineWord!.paste(text);
    } else if (_wordDocument != null) {
      _editWord(() => _wordDocument!.replaceSelection(text));
    }
  }

  void _handleWordDelete() {
    if (_mode == 'Draw') {
      _drawingModel.deleteSelected();
      _commitDrawing();
      return;
    }
    if (_offlineWord != null) {
      _offlineWord!.deleteSelection();
    } else if (_wordDocument?.selectedImage != null) {
      _editWordStructure(_wordDocument!.deleteSelectedImage);
    } else if (_wordDocument != null &&
        _wordDocument!.selectedText.isNotEmpty) {
      _editWord(() => _wordDocument!.replaceSelection(''));
    }
  }

  Widget _buildWordToolbar() {
    return switch (_mode) {
      'Edit' => WordEditToolbar(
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
        onFontFamilyTap: _showFontFamilySheet,
        onFontSizeChanged: (newSize) {
          _setEditorState(() => _fontSize = newSize);
          if (_offlineWord != null) {
            _offlineWord!.setFontSize(newSize);
          } else if (_wordDocument != null) {
            _editWord(() => _wordDocument!.setFontSize(newSize.toDouble()));
          }
        },
        onAlignmentChanged: (newAlign) {
          _setEditorState(() {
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
        },
        onToggleBold: () {
          if (_offlineWord != null) {
            _setEditorState(() => _offlineWord!.isBold = !_offlineWord!.isBold);
            _offlineWord!.toggleBold();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleBold);
          }
        },
        onToggleItalic: () {
          if (_offlineWord != null) {
            _setEditorState(
              () => _offlineWord!.isItalic = !_offlineWord!.isItalic,
            );
            _offlineWord!.toggleItalic();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleItalic);
          }
        },
        onToggleUnderline: () {
          if (_offlineWord != null) {
            _setEditorState(
              () => _offlineWord!.isUnderline = !_offlineWord!.isUnderline,
            );
            _offlineWord!.toggleUnderline();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleUnderline);
          }
        },
        onToggleStrikethrough: () {
          if (_offlineWord != null) {
            _setEditorState(
              () => _offlineWord!.isStrikethrough =
                  !_offlineWord!.isStrikethrough,
            );
            _offlineWord!.toggleStrikethrough();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleStrikethrough);
          }
        },
        onFontColorTap: _showFontColorSheet,
        onHighlightColorTap: _showHighlightColorSheet,
        onCut: _handleWordCut,
        onPaste: _handleWordPaste,
        onCopy: _handleWordCopy,
        onDelete: _handleWordDelete,
        onBulletList: () {
          if (_offlineWord != null) {
            _setEditorState(() {
              _offlineWord!.isBulletList = !_offlineWord!.isBulletList;
              if (_offlineWord!.isBulletList) {
                _offlineWord!.isOrderedList = false;
              }
            });
            _offlineWord!.toggleBulletList();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleBulletList);
          }
        },
        onNumberedList: () {
          if (_offlineWord != null) {
            _setEditorState(() {
              _offlineWord!.isOrderedList = !_offlineWord!.isOrderedList;
              if (_offlineWord!.isOrderedList) {
                _offlineWord!.isBulletList = false;
              }
            });
            _offlineWord!.toggleNumberedList();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleNumberedList);
          }
        },
        onIndentDecrease: () {
          if (_offlineWord != null) {
            _offlineWord!.decreaseIndent();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.decreaseIndent);
          }
        },
        onIndentIncrease: () {
          if (_offlineWord != null) {
            _offlineWord!.increaseIndent();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.increaseIndent);
          }
        },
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
        onInsertPageBreak: _handleInsertPageBreak,
        onInsertImage: _handleInsertImage,
        onInsertCamera: (Platform.isAndroid || Platform.isIOS)
            ? () => _runWordMedia(() => _wordMedia.image(camera: true))
            : null,
        onReplaceImage: () =>
            _runWordMedia(() => _wordMedia.image(replace: true)),
        onResizeImage: () => _runWordMedia(_wordMedia.resizeImage),
        onInsertTable: () => _runWordMedia(_wordMedia.insertTable),
        onTableAction: (action) =>
            _runWordMedia(() => _wordMedia.tableAction(action)),
        onTableMenuOpened: () => _offlineWord?.preserveSelection(),
        onTableMenuCancelled: () => _offlineWord?.clearPreservedSelection(),
      ),
      'Draw' => WordDrawToolbar(
        onInsert: _drawingModel.strokes.isEmpty ? null : _insertDrawingObjects,
        isDrawingEnabled: _isDrawingEnabled,
        drawColor: _drawColor,
        strokeWidth: _strokeWidth,
        onToggleDraw: () =>
            _setEditorState(() => _isDrawingEnabled = !_isDrawingEnabled),
        onColorTap: _showDrawColorSheet,
        onThicknessTap: _showStrokeThicknessSheet,
        onDelete: () {
          _drawingModel.deleteSelected();
          _commitDrawing();
        },
        onClear: () {
          _setEditorState(() {
            _drawingModel.clear();
            _drawingHistory.commit();
          });
        },
      ),
      'Review' => WordReviewToolbar(
        markupMode: _review.markupMode,
        onMarkupMode: _offlineWord == null
            ? null
            : (mode) => _runReview('markupMode', {'mode': mode}),
        hasSelection: _review.changes.any(
          (e) => e.id == _review.activeChangeId,
        ),
        hasChanges: _review.changes.isNotEmpty,
        hasComments: _review.comments.isNotEmpty,
        onPreviousChange: () => _navigateChange(-1),
        onNextChange: () => _navigateChange(1),
        onAcceptAll: () => _runReview('acceptAll'),
        onRejectAll: () => _runReview('rejectAll'),
        trackChanges: _review.tracking,
        showChanges: _review.showChanges,
        onToggleTrackChanges: () =>
            _runReview('tracking', {'enabled': !_review.tracking}),
        onToggleShowChanges: () =>
            _runReview('showChanges', {'enabled': !_review.showChanges}),
        onAccept: () => _decideReview(true),
        onReject: () => _decideReview(false),
        onComment: _handleAddComment,
        onPrevious: () => _navigateComment(-1),
        onNext: () => _navigateComment(1),
        onAuthor: _handleAuthorInfo,
      ),
      _ => const SizedBox.shrink(),
    };
  }
}

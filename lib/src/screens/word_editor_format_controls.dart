part of 'document_editor_page.dart';

extension _WordFormatControls on _DocumentEditorPageState {
  Future<void> _showFontFamilySheet() async {
    await _offlineWord?.preserveSelection();
    if (!mounted) return;
    try {
      final font = await showWordFontMenu(
        context,
        anchorKey: _wordFontFamilyKey,
        selectedFont:
            _offlineWord?.fontFamily ??
            _wordDocument?.fontFamily ??
            _selectedFont,
      );
      if (!mounted || font == null) return;
      _setEditorState(() => _selectedFont = font);
      if (_offlineWord != null) {
        _offlineWord!.setFontFamily(font);
      } else if (_wordDocument != null) {
        _editWord(() => _wordDocument!.setFontFamily(font));
      }
    } finally {
      _offlineWord?.clearPreservedSelection();
    }
  }

  Future<void> _showWordColorPalette(WidgetBuilder builder) {
    final box =
        _wordToolbarKey.currentContext!.findRenderObject()! as RenderBox;
    final top = box.localToGlobal(Offset(0, box.size.height)).dy + 4;
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black26,
      transitionDuration: AppMotion.resolve(context, AppMotion.enter),
      pageBuilder: (context, animation, secondaryAnimation) {
        final media = MediaQuery.of(context);
        final availableHeight =
            (media.size.height -
                    media.viewInsets.bottom -
                    media.padding.bottom -
                    top -
                    12)
                .clamp(0.0, media.size.height);
        return wordPopupContent(
          context,
          (context) => Stack(
            children: [
              Positioned(
                top: top,
                left: 12,
                right: 12,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 420,
                      maxHeight: availableHeight,
                    ),
                    child: Material(
                      key: const ValueKey('word-color-palette'),
                      elevation: 8,
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(16),
                      clipBehavior: Clip.antiAlias,
                      child: SingleChildScrollView(child: builder(context)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showFontColorSheet() async {
    await _offlineWord?.preserveSelection();
    if (!mounted) return;
    final currentColor = _offlineWord != null
        ? _parseHexColor(_offlineWord!.fontColor, Colors.black)
        : _parseHexColor(_wordDocument?.fontColor ?? '000000', Colors.black);
    final strings = WordLocalizations.of(context);
    final palette = [
      (strings.wordUi('black'), Colors.black, '#000000'),
      (strings.wordUi('darkGray'), Color(0xFF424242), '#424242'),
      (strings.wordUi('red'), Color(0xFFE53935), '#E53935'),
      (strings.wordUi('blue'), Color(0xFF1E88E5), '#1E88E5'),
      (strings.wordUi('green'), Color(0xFF43A047), '#43A047'),
      (strings.wordUi('orange'), Color(0xFFFB8C00), '#FB8C00'),
      (strings.wordUi('purple'), Color(0xFF8E24AA), '#8E24AA'),
    ];
    await _showWordColorPalette(
      (context) => SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                strings.wordUi('fontColor'),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final (label, color, hex) in palette)
                    InkWell(
                      key: ValueKey('word-color-$label'),
                      onTap: () {
                        Navigator.pop(context);
                        _setEditorState(() => _fontColor = color);
                        if (_offlineWord != null) {
                          _offlineWord!.setFontColor(hex);
                        } else if (_wordDocument != null) {
                          _editWord(() => _wordDocument!.setFontColor(hex));
                        }
                      },
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: currentColor == color
                                ? Colors.blue.shade900
                                : Colors.black12,
                            width: currentColor == color ? 3 : 1,
                          ),
                        ),
                        child: currentColor == color
                            ? const AppIconifyMaterial(
                                Icons.check,
                                size: 20,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    _offlineWord?.clearPreservedSelection();
  }

  Future<void> _showHighlightColorSheet() async {
    await _offlineWord?.preserveSelection();
    if (!mounted) return;
    final currentColor = _offlineWord != null
        ? _parseHighlightColor(_offlineWord!.highlightColor, Colors.transparent)
        : wordHighlightColor(_wordDocument?.highlightColor) ??
              Colors.transparent;
    final strings = WordLocalizations.of(context);
    final palette = [
      (strings.wordUi('noColor'), Colors.transparent, '', 'none'),
      (strings.wordUi('yellow'), Color(0xFFFFFF00), '#FFFF00', 'yellow'),
      (strings.wordUi('brightGreen'), Color(0xFF00FF00), '#00FF00', 'green'),
      (strings.wordUi('cyan'), Color(0xFF00FFFF), '#00FFFF', 'cyan'),
      (strings.wordUi('pink'), Color(0xFFFF00FF), '#FF00FF', 'magenta'),
      (
        strings.wordUi('darkYellow'),
        Color(0xFF808000),
        '#808000',
        'darkYellow',
      ),
    ];
    await _showWordColorPalette(
      (context) => SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                strings.wordUi('highlightColor'),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final (label, color, hex, val) in palette)
                    InkWell(
                      key: ValueKey('word-color-$label'),
                      onTap: () {
                        Navigator.pop(context);
                        _setEditorState(() => _highlightColor = color);
                        if (_offlineWord != null) {
                          _offlineWord!.setHighlightColor(hex);
                        } else if (_wordDocument != null) {
                          _editWord(
                            () => _wordDocument!.setHighlightColor(val),
                          );
                        }
                      },
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: color == Colors.transparent
                              ? Colors.grey.shade100
                              : color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: currentColor == color
                                ? Colors.blue.shade900
                                : Colors.black12,
                            width: currentColor == color ? 3 : 1,
                          ),
                        ),
                        child: color == Colors.transparent
                            ? (currentColor == color
                                  ? const AppIconifyMaterial(
                                      Icons.check,
                                      size: 20,
                                      color: Colors.black87,
                                    )
                                  : const AppIconifyMaterial(
                                      Icons.format_color_reset_outlined,
                                      size: 18,
                                      color: Colors.black54,
                                    ))
                            : (currentColor == color
                                  ? const AppIconifyMaterial(
                                      Icons.check,
                                      size: 20,
                                      color: Colors.black87,
                                    )
                                  : null),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    _offlineWord?.clearPreservedSelection();
  }

  void _showDrawColorSheet() {
    const palette = [
      Color(0xFFEF4444),
      Color(0xFF2563EB),
      Color(0xFF16A34A),
      Color(0xFF000000),
      Color(0xFFF97316),
      Color(0xFF8B5CF6),
    ];
    _showWordColorPalette(
      (context) => SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                WordLocalizations.of(context).wordUi('drawColor'),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final color in palette)
                    InkWell(
                      onTap: () {
                        Navigator.pop(context);
                        _setEditorState(() => _drawColor = color);
                      },
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _drawColor == color
                                ? Colors.blue.shade900
                                : Colors.black12,
                            width: _drawColor == color ? 3 : 1,
                          ),
                        ),
                        child: _drawColor == color
                            ? const AppIconifyMaterial(
                                Icons.check,
                                size: 20,
                                color: Colors.white,
                              )
                            : null,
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

  void _showStrokeThicknessSheet() {
    const sizes = [2.0, 3.5, 5.0, 7.0, 10.0];
    showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => wordPopupContent(
        context,
        (context) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Độ dày nét vẽ',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                for (final s in sizes)
                  ListTile(
                    title: Row(
                      children: [
                        Container(
                          width: 120,
                          height: s,
                          decoration: BoxDecoration(
                            color: _drawColor,
                            borderRadius: BorderRadius.circular(s / 2),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Text('${s.toStringAsFixed(1)} pt'),
                      ],
                    ),
                    trailing: _strokeWidth == s
                        ? const AppIconifyMaterial(
                            Icons.check,
                            color: Color(0xFF1B5EBE),
                          )
                        : null,
                    onTap: () {
                      Navigator.pop(context);
                      _setEditorState(() => _strokeWidth = s);
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

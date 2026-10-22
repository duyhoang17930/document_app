part of 'docx_document.dart';

extension DocxFormatting on DocxDocument {
  XmlElement? get _selectedParagraph =>
      paragraphs.elementAtOrNull(selectedParagraphIndex);
  (int, int) get selectionRange {
    final length = _selectedParagraph == null
        ? 0
        : DocxDocument.paragraphText(_selectedParagraph!).length;
    final a = (_selectionStart ?? 0).clamp(0, length);
    final b = (_selectionEnd ?? length).clamp(0, length);
    return a <= b ? (a, b) : (b, a);
  }

  String get selectedText {
    final (start, end) = selectionRange;
    return _selectedParagraph == null
        ? ''
        : DocxDocument.paragraphText(_selectedParagraph!).substring(start, end);
  }

  void replaceSelection(String value) {
    final paragraph = _selectedParagraph;
    if (paragraph == null) return;
    final (start, end) = selectionRange;
    replaceParagraphText(
      selectedParagraphIndex,
      DocxDocument.paragraphText(paragraph).replaceRange(start, end, value),
    );
    selectText(
      selectedParagraphIndex,
      start + value.length,
      start + value.length,
      keepTyping: true,
    );
  }

  List<XmlElement> get _selectedRuns {
    final paragraph = _selectedParagraph;
    if (paragraph == null) return [];
    final (start, end) = selectionRange;
    var offset = 0;
    final result = <XmlElement>[];
    for (final run in _runs(paragraph)) {
      final next = offset + _length(run);
      if (start == end
          ? (start > offset && start <= next) ||
                (start == 0 && offset == 0 && next > 0)
          : offset < end && next > start) {
        result.add(run);
      }
      offset = next;
    }
    return start == end ? result.take(1).toList() : result;
  }

  String? _property(String name, [String attribute = 'val']) {
    if (_typingProperties.containsKey(name)) {
      return _typingProperties[name]?[attribute];
    }
    return _val(
      _child(_child(_selectedRuns.firstOrNull, 'rPr'), name),
      attribute,
    );
  }

  bool _enabled(String name) {
    bool enabled(XmlElement run) {
      final property = _child(_child(run, 'rPr'), name);
      return property != null &&
          !['0', 'false', 'off', 'none'].contains(_val(property));
    }

    if (_typingProperties.containsKey(name)) {
      return !['0', 'false', 'off', 'none', null].contains(_property(name));
    }
    return _selectedRuns.isNotEmpty && _selectedRuns.every(enabled);
  }

  bool get isBold => _enabled('b');
  bool get isItalic => _enabled('i');
  bool get isUnderlined => _enabled('u');
  bool get isStrikethrough => _enabled('strike');
  String get fontFamily => _property('rFonts', 'ascii') ?? 'Calibri';
  double get fontSize => (double.tryParse(_property('sz') ?? '') ?? 24) / 2;
  String get fontColor => _property('color') ?? '000000';
  String get highlightColor => _property('highlight') ?? 'none';
  void _format(String name, Map<String, String>? attributes) {
    if (_selectedParagraph == null) return;
    final (start, end) = selectionRange;
    if (start == end) {
      _typingProperties[name] = attributes;
      return;
    }
    package.patchXml('word/document.xml', (document) {
      for (final run in _runsInRange(
        _paragraphAt(document, selectedParagraphIndex),
        start,
        end,
      )) {
        _recordPropertyChange(run, 'rPr');
        _setProperty(run, 'rPr', name, attributes);
      }
    });
  }

  void toggleBold() => _format('b', {'val': isBold ? '0' : '1'});
  void toggleItalic() => _format('i', {'val': isItalic ? '0' : '1'});
  void toggleUnderline() =>
      _format('u', {'val': isUnderlined ? 'none' : 'single'});
  void toggleStrikethrough() =>
      _format('strike', {'val': isStrikethrough ? '0' : '1'});
  void setFontFamily(String family) =>
      _format('rFonts', {'ascii': family, 'hAnsi': family, 'cs': family});
  void setFontSize(double pt) =>
      _format('sz', {'val': (pt * 2).round().toString()});
  void setFontColor(String hex) =>
      _format('color', {'val': hex.replaceAll('#', '').toUpperCase()});
  void setHighlightColor(String color) =>
      _format('highlight', {'val': color.isEmpty ? 'none' : color});

  /// Clear only character formatting in the selected range. Keep review marks,
  /// links, fields, paragraph layout and neighboring characters intact.
  void clearTextFormatting() {
    const names = {
      'rStyle',
      'rFonts',
      'b',
      'bCs',
      'i',
      'iCs',
      'u',
      'strike',
      'dstrike',
      'color',
      'highlight',
      'sz',
      'szCs',
      'caps',
      'smallCaps',
      'vertAlign',
      'spacing',
      'position',
      'kern',
      'shd',
      'bdr',
    };
    final (start, end) = selectionRange;
    if (start == end) {
      for (final name in names) {
        _typingProperties[name] = null;
      }
      return;
    }
    package.patchXml('word/document.xml', (document) {
      for (final run in _runsInRange(
        _paragraphAt(document, selectedParagraphIndex),
        start,
        end,
      )) {
        _recordPropertyChange(run, 'rPr');
        final properties = _child(run, 'rPr');
        properties?.children.removeWhere(
          (node) =>
              node is XmlElement &&
              DocxDocument.isWordElement(node) &&
              names.contains(node.name.local),
        );
      }
    });
    _typingProperties.clear();
  }

  String get alignment =>
      _val(_child(_child(_selectedParagraph, 'pPr'), 'jc')) ?? 'left';
  void setAlignment(String align) => _paragraphProperty('jc', {'val': align});
  void _paragraphProperty(String name, Map<String, String>? attributes) {
    if (_selectedParagraph == null) return;
    package.patchXml('word/document.xml', (document) {
      final paragraph = _paragraphAt(document, selectedParagraphIndex);
      _recordPropertyChange(paragraph, 'pPr');
      _setProperty(paragraph, 'pPr', name, attributes);
    });
  }

  void increaseIndent() => _changeIndent(720);
  void decreaseIndent() => _changeIndent(-720);
  void _changeIndent(int delta) {
    final ind = _child(_child(_selectedParagraph, 'pPr'), 'ind');
    final current = int.tryParse(_val(ind, 'left') ?? '') ?? 0;
    final attributes = <String, String>{
      if (ind != null)
        for (final a in ind.attributes) a.name.local: a.value,
      'left': (current + delta).clamp(0, 100000).toString(),
    };
    _paragraphProperty('ind', attributes);
  }
}

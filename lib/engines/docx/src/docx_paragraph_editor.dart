part of 'docx_engine.dart';

class _ParagraphEditor extends StatefulWidget {
  const _ParagraphEditor({
    super.key,
    required this.paragraph,
    this.readOnly = false,
    required this.onChanged,
    this.onFocused,
    this.initialSelection,
    this.listLabel,
    required this.onSelection,
    required this.onInsertPageBreak,
    required this.onFormat,
  });
  final bool readOnly;
  final VoidCallback onInsertPageBreak;
  final ValueChanged<String> onFormat;
  final XmlElement paragraph;
  final ValueChanged<String> onChanged;
  final VoidCallback? onFocused;
  final TextSelection? initialSelection;
  final String? listLabel;
  final void Function(TextSelection selection, bool keepTyping) onSelection;

  @override
  State<_ParagraphEditor> createState() => _ParagraphEditorState();
}

class _ParagraphEditorState extends State<_ParagraphEditor> {
  late final _StyledParagraphController controller;
  late final FocusNode _focusNode;
  bool _updating = false;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(
      onKeyEvent: (_, event) {
        if (widget.readOnly) return KeyEventResult.ignored;
        final keyboard = HardwareKeyboard.instance;
        final composing = controller.value.composing;
        if ((event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.numpadEnter) &&
            (keyboard.isShiftPressed ||
                keyboard.isControlPressed ||
                keyboard.isMetaPressed) &&
            !keyboard.isAltPressed &&
            !(composing.isValid && !composing.isCollapsed)) {
          if (event is KeyDownEvent) {
            widget.onSelection(controller.selection, true);
            widget.onInsertPageBreak();
          }
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
    );
    _focusNode.addListener(() {
      if (_focusNode.hasFocus) {
        widget.onFocused?.call();
        widget.onSelection(controller.selection, false);
      }
    });
    controller = _StyledParagraphController(widget.paragraph);
    if (widget.initialSelection != null) {
      controller.selection = widget.initialSelection!;
    }
    controller.addListener(() {
      if (!_updating &&
          _focusNode.hasFocus &&
          controller.text == DocxDocument.paragraphText(widget.paragraph)) {
        widget.onSelection(controller.selection, false);
      }
    });
  }

  @override
  void didUpdateWidget(covariant _ParagraphEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.readOnly && _focusNode.hasFocus) _focusNode.unfocus();
    _updating = true;
    controller.paragraph = widget.paragraph;
    final text = DocxDocument.paragraphText(widget.paragraph);
    if (controller.text != text) {
      controller.value = TextEditingValue(
        text: text,
        // External changes (undo/redo) must not always move the caret to
        // the paragraph's end, which can also trigger a scroll reveal.
        selection: controller.selection.isValid
            ? TextSelection(
                baseOffset: controller.selection.baseOffset.clamp(
                  0,
                  text.length,
                ),
                extentOffset: controller.selection.extentOffset.clamp(
                  0,
                  text.length,
                ),
                affinity: controller.selection.affinity,
                isDirectional: controller.selection.isDirectional,
              )
            : TextSelection.collapsed(offset: text.length),
      );
    }
    if (widget.initialSelection != null &&
        widget.initialSelection != controller.selection) {
      controller.selection = widget.initialSelection!;
    }
    _updating = false;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final properties = widget.paragraph.childElements
        .where((node) => node.name.local == 'pPr')
        .firstOrNull;
    final alignment = properties?.childElements
        .where((node) => node.name.local == 'jc')
        .firstOrNull;
    return TextField(
      readOnly: widget.readOnly,
      canRequestFocus: !widget.readOnly,
      enableInteractiveSelection: !widget.readOnly,
      showCursor: !widget.readOnly,
      keyboardType: widget.readOnly
          ? TextInputType.none
          : TextInputType.multiline,
      focusNode: _focusNode,
      onTap: widget.readOnly
          ? null
          : () {
              widget.onFocused?.call();
              widget.onSelection(controller.selection, false);
            },
      controller: controller,
      contextMenuBuilder: (context, state) => widget.readOnly
          ? AdaptiveTextSelectionToolbar.editableText(editableTextState: state)
          : _WordTextSelectionMenu(editable: state, onFormat: widget.onFormat),
      minLines: 1,
      maxLines: null,
      textInputAction: TextInputAction.newline,
      textAlign: switch (alignment == null
          ? null
          : _attribute(alignment, 'val')) {
        'center' => TextAlign.center,
        'right' || 'end' => TextAlign.right,
        'both' => TextAlign.justify,
        _ => TextAlign.left,
      },
      style: const TextStyle(fontSize: 16, color: Colors.black),
      decoration: InputDecoration(
        prefixText: widget.listLabel,
        isDense: true,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        errorBorder: InputBorder.none,
        focusedErrorBorder: InputBorder.none,
        filled: false,
        contentPadding: EdgeInsets.symmetric(vertical: 4),
      ),
      onChanged: (value) {
        if (widget.readOnly) return;
        widget.onChanged(value);
        widget.onSelection(controller.selection, true);
      },
    );
  }
}

class _WordTextSelectionMenu extends StatefulWidget {
  const _WordTextSelectionMenu({
    required this.editable,
    required this.onFormat,
  });
  final EditableTextState editable;
  final ValueChanged<String> onFormat;
  @override
  State<_WordTextSelectionMenu> createState() => _WordTextSelectionMenuState();
}

class _WordTextSelectionMenuState extends State<_WordTextSelectionMenu> {
  bool _formatting = false;
  @override
  Widget build(BuildContext context) {
    final state = widget.editable;
    final anchors = state.contextMenuAnchors;
    final vi = Localizations.localeOf(context).languageCode == 'vi';
    final selected =
        state.textEditingValue.selection.isValid &&
        !state.textEditingValue.selection.isCollapsed;
    final actions = _formatting
        ? <(String, String, VoidCallback?, Color)>[
            ('bold', 'B', () => _format('bold'), Colors.black),
            ('italic', 'I', () => _format('italic'), Colors.black),
            ('underline', 'U', () => _format('underline'), Colors.black),
            (
              'clear-format',
              vi ? 'Xóa định dạng' : 'Clear Formatting',
              () => _format('clear'),
              Colors.black,
            ),
          ]
        : <(String, String, VoidCallback?, Color)>[
            (
              'cut',
              vi ? 'Cắt' : 'Cut',
              selected
                  ? () => state.cutSelection(SelectionChangedCause.toolbar)
                  : null,
              Colors.black,
            ),
            (
              'copy',
              vi ? 'Sao chép' : 'Copy',
              selected
                  ? () => state.copySelection(SelectionChangedCause.toolbar)
                  : null,
              Colors.black,
            ),
            (
              'paste',
              vi ? 'Dán' : 'Paste',
              state.pasteEnabled
                  ? () => state.pasteText(SelectionChangedCause.toolbar)
                  : null,
              Colors.black,
            ),
            (
              'delete',
              vi ? 'Xóa' : 'Delete',
              selected
                  ? () {
                      final value = state.textEditingValue;
                      final selection = value.selection;
                      state.userUpdateTextEditingValue(
                        TextEditingValue(
                          text: value.text.replaceRange(
                            selection.start,
                            selection.end,
                            '',
                          ),
                          selection: TextSelection.collapsed(
                            offset: selection.start,
                          ),
                        ),
                        SelectionChangedCause.toolbar,
                      );
                      state.hideToolbar();
                    }
                  : null,
              const Color(0xFFFF3B30),
            ),
            (
              'format',
              vi ? 'Định dạng' : 'Format',
              selected ? () => setState(() => _formatting = true) : null,
              Colors.black,
            ),
          ];
    return TextSelectionToolbar(
      anchorAbove: anchors.primaryAnchor,
      anchorBelow: anchors.secondaryAnchor ?? anchors.primaryAnchor,
      children: [
        Material(
          key: const ValueKey('word-selection-menu'),
          color: const Color(0xFFF7F7F7),
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: (MediaQuery.sizeOf(context).width - 24).clamp(0, 390),
            height: 40,
            child: Row(
              children: [
                for (var i = 0; i < actions.length; i++) ...[
                  if (i > 0)
                    const VerticalDivider(
                      width: .5,
                      thickness: .5,
                      color: Color(0xFFD1D1D6),
                    ),
                  Expanded(
                    flex:
                        actions[i].$1 == 'copy' ||
                            actions[i].$1 == 'format' ||
                            actions[i].$1 == 'clear-format'
                        ? 2
                        : 1,
                    child: TextButton(
                      key: ValueKey('word-selection-${actions[i].$1}'),
                      onPressed: actions[i].$3,
                      style: TextButton.styleFrom(
                        foregroundColor: actions[i].$4,
                        minimumSize: Size.zero,
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        shape: const RoundedRectangleBorder(),
                      ),
                      child: Text(
                        actions[i].$2,
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: 'SFProText',
                          fontSize: 13,
                          fontWeight: _formatting && i == 0
                              ? FontWeight.bold
                              : FontWeight.normal,
                          fontStyle: _formatting && i == 1
                              ? FontStyle.italic
                              : FontStyle.normal,
                          decoration: _formatting && i == 2
                              ? TextDecoration.underline
                              : TextDecoration.none,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _format(String action) {
    widget.editable.hideToolbar();
    widget.onFormat(action);
  }
}

class _StyledParagraphController extends TextEditingController {
  _StyledParagraphController(this.paragraph)
    : super(text: DocxDocument.paragraphText(paragraph));

  XmlElement paragraph;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    // During IME composition keep the editing value intact.
    if (text != DocxDocument.paragraphText(paragraph) ||
        (withComposing &&
            value.composing.isValid &&
            !value.composing.isCollapsed)) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final spans = <InlineSpan>[];
    for (final node in DocxDocument.paragraphContent(paragraph)) {
      final content = switch (node.name.local) {
        't' => node.innerText,
        'tab' => '\t',
        'br' || 'cr' => '\n',
        _ => null,
      };
      if (content == null) continue;
      final run = node.ancestors
          .whereType<XmlElement>()
          .where((node) => node.name.local == 'r')
          .firstOrNull;
      final properties = run?.childElements
          .where((node) => node.name.local == 'rPr')
          .firstOrNull;
      XmlElement? property(String name) => properties?.childElements
          .where((node) => node.name.local == name)
          .firstOrNull;
      bool enabled(String name) {
        final node = property(name);
        return node != null &&
            !const [
              '0',
              'false',
              'off',
              'none',
            ].contains(_attribute(node, 'val'));
      }

      final size = double.tryParse(
        property('sz') == null ? '' : _attribute(property('sz')!, 'val') ?? '',
      );
      final colorValue = property('color') == null
          ? null
          : _attribute(property('color')!, 'val');
      final rgb = colorValue == null || colorValue.length != 6
          ? null
          : int.tryParse(colorValue, radix: 16);
      final fontFamily = property('rFonts') == null
          ? null
          : _attribute(property('rFonts')!, 'ascii');
      final highlight = _attribute(
        property('highlight') ?? XmlElement(XmlName('unused')),
        'val',
      );
      spans.add(
        TextSpan(
          text: content,
          style: TextStyle(
            fontFamily: fontFamily,
            fontWeight: enabled('b') ? FontWeight.bold : FontWeight.normal,
            fontStyle: enabled('i') ? FontStyle.italic : FontStyle.normal,
            decoration: TextDecoration.combine([
              if (enabled('u')) TextDecoration.underline,
              if (enabled('strike')) TextDecoration.lineThrough,
            ]),
            fontSize: size == null ? null : size / 2,
            color: rgb == null ? null : Color(0xff000000 | rgb),
            backgroundColor: wordHighlightColor(highlight),
          ),
        ),
      );
    }
    return TextSpan(style: style, children: spans);
  }
}

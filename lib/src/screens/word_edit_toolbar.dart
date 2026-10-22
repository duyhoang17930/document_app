import 'package:flutter/material.dart';
import 'word_ui_tokens.dart';

class WordEditToolbar extends StatelessWidget {
  const WordEditToolbar({
    super.key,
    this.fontFamilyKey,
    this.paragraphTools = false,
    this.onSelectionMenuOpened,
    this.onSelectionMenuClosed,
    required this.selectedFont,
    required this.fontSize,
    required this.alignment,
    required this.isBold,
    required this.isItalic,
    required this.isUnderlined,
    required this.isStrikethrough,
    this.isBulletList = false,
    this.isNumberedList = false,
    required this.fontColor,
    required this.highlightColor,
    required this.onFontFamilyTap,
    required this.onFontSizeChanged,
    required this.onAlignmentChanged,
    required this.onToggleBold,
    required this.onToggleItalic,
    required this.onToggleUnderline,
    required this.onToggleStrikethrough,
    required this.onFontColorTap,
    required this.onHighlightColorTap,
    required this.onCut,
    required this.onPaste,
    required this.onCopy,
    required this.onDelete,
    required this.onBulletList,
    required this.onNumberedList,
    required this.onIndentDecrease,
    required this.onIndentIncrease,
  });

  final VoidCallback? onSelectionMenuOpened, onSelectionMenuClosed;
  final bool paragraphTools;
  final Key? fontFamilyKey;
  final String selectedFont;
  final int fontSize;
  final String alignment; // 'left', 'center', 'right', 'both'
  final bool isBold;
  final bool isItalic;
  final bool isUnderlined;
  final bool isStrikethrough;
  final bool isBulletList;
  final bool isNumberedList;
  final Color fontColor;
  final Color highlightColor;

  final VoidCallback onFontFamilyTap;
  final ValueChanged<int> onFontSizeChanged;
  final ValueChanged<String> onAlignmentChanged;
  final VoidCallback onToggleBold;
  final VoidCallback onToggleItalic;
  final VoidCallback onToggleUnderline;
  final VoidCallback onToggleStrikethrough;
  final VoidCallback onFontColorTap;
  final VoidCallback onHighlightColorTap;
  final VoidCallback onCut;
  final VoidCallback onPaste;
  final VoidCallback onCopy;
  final VoidCallback onDelete;
  final VoidCallback onBulletList;
  final VoidCallback onNumberedList;
  final VoidCallback onIndentDecrease;
  final VoidCallback onIndentIncrease;

  @override
  Widget build(BuildContext context) {
    final s = wordStrings(context);
    final tools = paragraphTools
        ? <Widget>[
            _tool(
              s.wordAlignLeft,
              Icons.format_align_left_rounded,
              () => onAlignmentChanged('left'),
              alignment == 'left',
            ),
            _tool(
              s.wordAlignCenter,
              Icons.format_align_center_rounded,
              () => onAlignmentChanged('center'),
              alignment == 'center',
            ),
            _tool(
              s.wordAlignRight,
              Icons.format_align_right_rounded,
              () => onAlignmentChanged('right'),
              alignment == 'right',
            ),
            _tool(
              s.wordAlignJustify,
              Icons.format_align_justify_rounded,
              () => onAlignmentChanged('both'),
              alignment == 'both',
            ),
            _tool(
              s.wordBullets,
              Icons.format_list_bulleted_rounded,
              onBulletList,
              isBulletList,
            ),
            _tool(
              s.wordNumbering,
              Icons.format_list_numbered_rounded,
              onNumberedList,
              isNumberedList,
            ),
            _tool(
              s.wordIndentLess,
              Icons.format_indent_decrease_rounded,
              onIndentDecrease,
            ),
            _tool(
              s.wordIndentMore,
              Icons.format_indent_increase_rounded,
              onIndentIncrease,
            ),
          ]
        : <Widget>[
            Tooltip(
              message: s.wordFont,
              child: InkWell(
                key: fontFamilyKey,
                onTap: onFontFamilyTap,
                borderRadius: WordUi.radius,
                child: Container(
                  key: const ValueKey('word-font-button'),
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(selectedFont),
                      const Icon(Icons.expand_more_rounded, size: 20),
                    ],
                  ),
                ),
              ),
            ),
            PopupMenuButton<int>(
              tooltip: s.wordFontSize,
              initialValue: fontSize,
              onOpened: onSelectionMenuOpened,
              onCanceled: onSelectionMenuClosed,
              onSelected: (size) {
                onFontSizeChanged(size);
                onSelectionMenuClosed?.call();
              },
              itemBuilder: (_) => [
                for (final size in {
                  8,
                  10,
                  11,
                  12,
                  14,
                  16,
                  18,
                  20,
                  24,
                  28,
                  32,
                  36,
                  48,
                  72,
                  fontSize,
                }.toList()..sort())
                  PopupMenuItem(value: size, child: Text('$size')),
              ],
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text('$fontSize'),
              ),
            ),
            _tool(s.wordBold, Icons.format_bold_rounded, onToggleBold, isBold),
            _tool(
              s.wordItalic,
              Icons.format_italic_rounded,
              onToggleItalic,
              isItalic,
            ),
            _tool(
              s.wordUnderline,
              Icons.format_underlined_rounded,
              onToggleUnderline,
              isUnderlined,
            ),
            _tool(
              s.wordStrike,
              Icons.format_strikethrough_rounded,
              onToggleStrikethrough,
              isStrikethrough,
            ),
            _tool(
              s.wordFontColor,
              Icons.format_color_text_rounded,
              onFontColorTap,
              false,
              fontColor,
            ),
            _tool(
              s.wordHighlight,
              Icons.border_color_outlined,
              onHighlightColorTap,
              false,
              highlightColor,
            ),
            _tool(s.wordCut, Icons.content_cut_rounded, onCut),
            _tool(s.wordCopy, Icons.content_copy_rounded, onCopy),
            _tool(s.wordPaste, Icons.content_paste_rounded, onPaste),
            _tool(s.wordDelete, Icons.backspace_outlined, onDelete),
          ];
    return Material(
      color: WordUi.surface(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Wrap(spacing: 4, runSpacing: 4, children: tools),
      ),
    );
  }

  Widget _tool(
    String label,
    IconData icon,
    VoidCallback action, [
    bool selected = false,
    Color? swatch,
  ]) => Semantics(
    selected: selected,
    child: Tooltip(
      message: label,
      child: Material(
        color: selected ? WordUi.selected : Colors.transparent,
        borderRadius: WordUi.radius,
        child: IconButton(
          onPressed: action,
          tooltip: label,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22, color: selected ? WordUi.blue : null),
              if (swatch != null)
                Container(width: 20, height: 3, color: swatch),
            ],
          ),
        ),
      ),
    ),
  );
}

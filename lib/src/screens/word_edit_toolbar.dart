import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart'
    show EditorToolbarMetrics;
import 'word_ui_tokens.dart';
import 'word_asset_icon.dart';
import 'word_ribbon.dart';

class WordEditToolbar extends StatelessWidget {
  const WordEditToolbar({
    super.key,
    this.enabled = true,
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
  final bool enabled;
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
    Widget tool(
      String label,
      String asset,
      VoidCallback action, [
      bool selected = false,
      Color? swatch,
    ]) => Semantics(
      enabled: enabled,
      selected: enabled && selected,
      child: Tooltip(
        message: label,
        child: Material(
          color: enabled && selected
              ? WordUi.selectedColor(context)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          child: InkWell(
            onTap: enabled ? action : null,
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: 34,
              height: 30,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    WordAssetIcon(
                      'word_editor/toolbar/$asset',
                      size: EditorToolbarMetrics.iconSize,
                      color: enabled
                          ? Theme.of(context).colorScheme.onSurface
                          : Theme.of(context).disabledColor,
                      preserveLightColors: true,
                    ),
                    if (swatch != null)
                      Container(
                        margin: const EdgeInsets.only(top: 1),
                        width: 16,
                        height: 2,
                        decoration: BoxDecoration(
                          color: swatch == Colors.transparent
                              ? Theme.of(context).dividerColor
                              : swatch,
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Widget divider() => const Padding(
      padding: EdgeInsets.symmetric(horizontal: 10),
      child: SizedBox(
        width: 1,
        height: 58,
        child: ColoredBox(color: Color(0xFFE5E5E5)),
      ),
    );
    final alignmentTools = [
      tool(
        s.wordAlignLeft,
        'edit-align-left',
        () => onAlignmentChanged('left'),
        alignment == 'left',
      ),
      tool(
        s.wordAlignCenter,
        'edit-align-center',
        () => onAlignmentChanged('center'),
        alignment == 'center',
      ),
      tool(
        s.wordAlignRight,
        'edit-align-right',
        () => onAlignmentChanged('right'),
        alignment == 'right',
      ),
      tool(
        s.wordAlignJustify,
        'edit-align-justify',
        () => onAlignmentChanged('both'),
        alignment == 'both',
      ),
    ];
    return WordRibbon(
      height: 74,
      children: [
        if (!paragraphTools) ...[
          Column(
            children: [
              Row(
                children: [
                  tool(s.wordCut, 'edit-cut', onCut),
                  tool(s.wordPaste, 'edit-paste', onPaste),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  tool(s.wordCopy, 'edit-copy', onCopy),
                  tool(s.wordDelete, 'edit-delete', onDelete),
                ],
              ),
            ],
          ),
          divider(),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Tooltip(
                    message: s.wordFont,
                    child: InkWell(
                      key: fontFamilyKey,
                      onTap: enabled ? onFontFamilyTap : null,
                      child: Container(
                        key: const ValueKey('word-font-button'),
                        width: 138,
                        height: 30,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          border: Border.all(color: const Color(0xFFE8E8E8)),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                selectedFont,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: wordRibbonText.copyWith(fontSize: 13),
                              ),
                            ),
                            WordAssetIcon(
                              'word_editor/toolbar/topbar-dropdown-chevron',
                              size: 13,
                              color: enabled
                                  ? Theme.of(context).colorScheme.onSurface
                                  : Theme.of(context).disabledColor,
                              preserveLightColors: true,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    height: 30,
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xFFE8E8E8)),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Row(
                      children: [
                        tool(
                          '${s.wordFontSize} −',
                          'edit-font-size-minus',
                          () => onFontSizeChanged((fontSize - 1).clamp(1, 400)),
                        ),
                        PopupMenuButton<int>(
                          tooltip: s.wordFontSize,
                          enabled: enabled,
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
                          child: SizedBox(
                            width: 24,
                            child: Center(
                              child: Text(
                                '$fontSize',
                                style: wordRibbonText.copyWith(
                                  color: enabled
                                      ? Theme.of(context).colorScheme.onSurface
                                      : Theme.of(context).disabledColor,
                                ),
                              ),
                            ),
                          ),
                        ),
                        tool(
                          '${s.wordFontSize} +',
                          'edit-font-size-plus',
                          () => onFontSizeChanged((fontSize + 1).clamp(1, 400)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  tool(s.wordBold, 'edit-bold', onToggleBold, isBold),
                  tool(s.wordItalic, 'edit-italic', onToggleItalic, isItalic),
                  tool(
                    s.wordUnderline,
                    'edit-underline',
                    onToggleUnderline,
                    isUnderlined,
                  ),
                  tool(
                    s.wordStrike,
                    'edit-strikethrough',
                    onToggleStrikethrough,
                    isStrikethrough,
                  ),
                  const SizedBox(width: 4),
                  tool(
                    s.wordFontColor,
                    'edit-text-color',
                    onFontColorTap,
                    false,
                    fontColor,
                  ),
                  tool(
                    s.wordHighlight,
                    'edit-fill-color',
                    onHighlightColorTap,
                    false,
                    highlightColor,
                  ),
                ],
              ),
            ],
          ),
          divider(),
        ],
        Column(
          children: [
            Row(children: alignmentTools),
            const SizedBox(height: 4),
            Row(
              children: [
                tool(
                  s.wordBullets,
                  'edit-bulleted-list',
                  onBulletList,
                  isBulletList,
                ),
                tool(
                  s.wordNumbering,
                  'edit-numbered-list',
                  onNumberedList,
                  isNumberedList,
                ),
                tool(
                  s.wordIndentLess,
                  'edit-decrease-indent',
                  onIndentDecrease,
                ),
                tool(
                  s.wordIndentMore,
                  'edit-increase-indent',
                  onIndentIncrease,
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

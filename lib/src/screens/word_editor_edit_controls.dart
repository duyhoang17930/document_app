part of 'word_editor_ui.dart';

class WordEditToolbar extends StatelessWidget {
  const WordEditToolbar({
    super.key,
    this.fontFamilyKey,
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
    final l =
        Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        AppLocalizationsEn();
    final w = WordLocalizations.of(context);
    EditorActionView action(
      String id,
      String label,
      IconData icon,
      VoidCallback callback, {
      bool selected = false,
      String group = 'font',
      String? assetPath,
    }) => EditorActionView(
      id: 'word-$id',
      label: label,
      icon: icon,
      onPressed: callback,
      selected: selected,
      group: group,
      assetPath: assetPath,
    );
    final colors = OfficeAppColors.of(context);
    return Material(
      color: colors.editorChrome,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                KeyedSubtree(
                  key: fontFamilyKey,
                  child: EditorActionButton(
                    key: const ValueKey('word-font-button'),
                    action: action(
                      'font',
                      selectedFont,
                      Icons.font_download_rounded,
                      onFontFamilyTap,
                      assetPath: WordEditorAssets.toolbar('edit-font-family'),
                    ),
                  ),
                ),
                Row(
                  children: [
                    EditorActionButton(
                      iconOnly: true,
                      action: action(
                        'font-smaller',
                        l.editorFontSize,
                        Icons.remove_rounded,
                        () => onFontSizeChanged(math.max(8, fontSize - 1)),
                        assetPath: WordEditorAssets.toolbar(
                          'edit-font-size-minus',
                        ),
                      ),
                    ),
                    Text('$fontSize', style: EditorTypography.control),
                    EditorActionButton(
                      iconOnly: true,
                      action: action(
                        'font-larger',
                        l.editorFontSize,
                        Icons.add_rounded,
                        () => onFontSizeChanged(math.min(72, fontSize + 1)),
                        assetPath: WordEditorAssets.toolbar(
                          'edit-font-size-plus',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            EditorChromeRibbon(
              twoRows: true,
              actions: [
                action(
                  'cut',
                  l.editorCut,
                  Icons.content_cut_rounded,
                  onCut,
                  assetPath: WordEditorAssets.toolbar('edit-cut'),
                  group: 'clipboard',
                ),
                action(
                  'copy',
                  l.editorCopy,
                  Icons.copy_rounded,
                  onCopy,
                  assetPath: WordEditorAssets.toolbar('edit-copy'),
                  group: 'clipboard',
                ),
                action(
                  'paste',
                  l.editorPaste,
                  Icons.content_paste_rounded,
                  onPaste,
                  assetPath: WordEditorAssets.toolbar('edit-paste'),
                  group: 'clipboard',
                ),
                action(
                  'delete',
                  l.delete,
                  Icons.delete_outline_rounded,
                  onDelete,
                  assetPath: WordEditorAssets.toolbar('edit-delete'),
                  group: 'clipboard',
                ),
                action(
                  'bold',
                  l.editorBold,
                  Icons.format_bold_rounded,
                  onToggleBold,
                  selected: isBold,
                  assetPath: WordEditorAssets.toolbar('edit-bold'),
                ),
                action(
                  'italic',
                  l.editorItalic,
                  Icons.format_italic_rounded,
                  onToggleItalic,
                  selected: isItalic,
                  assetPath: WordEditorAssets.toolbar('edit-italic'),
                ),
                action(
                  'underline',
                  l.editorUnderline,
                  Icons.format_underlined_rounded,
                  onToggleUnderline,
                  selected: isUnderlined,
                  assetPath: WordEditorAssets.toolbar('edit-underline'),
                ),
                action(
                  'strike',
                  l.editorStrike,
                  Icons.strikethrough_s_rounded,
                  onToggleStrikethrough,
                  selected: isStrikethrough,
                  assetPath: WordEditorAssets.toolbar('edit-strikethrough'),
                ),
                action(
                  'color',
                  l.editorTextColor,
                  Icons.format_color_text_rounded,
                  onFontColorTap,
                  assetPath: WordEditorAssets.toolbar('edit-text-color'),
                ),
                action(
                  'highlight',
                  l.editorFillColor,
                  Icons.format_color_fill_rounded,
                  onHighlightColorTap,
                  assetPath: WordEditorAssets.toolbar('edit-fill-color'),
                ),
                action(
                  'left',
                  l.editorAlignLeft,
                  Icons.format_align_left_rounded,
                  () => onAlignmentChanged('left'),
                  selected: alignment == 'left',
                  group: 'alignment',
                  assetPath: WordEditorAssets.toolbar('edit-align-left'),
                ),
                action(
                  'center',
                  l.editorAlignCenter,
                  Icons.format_align_center_rounded,
                  () => onAlignmentChanged('center'),
                  selected: alignment == 'center',
                  group: 'alignment',
                  assetPath: WordEditorAssets.toolbar('edit-align-center'),
                ),
                action(
                  'right',
                  l.editorAlignRight,
                  Icons.format_align_right_rounded,
                  () => onAlignmentChanged('right'),
                  selected: alignment == 'right',
                  group: 'alignment',
                  assetPath: WordEditorAssets.toolbar('edit-align-right'),
                ),
                action(
                  'justify',
                  l.editorAlignMiddle,
                  Icons.format_align_justify_rounded,
                  () => onAlignmentChanged('both'),
                  selected: alignment == 'both',
                  group: 'alignment',
                  assetPath: WordEditorAssets.toolbar('edit-align-justify'),
                ),
                action(
                  'bullets',
                  w.wordUi('bulletList'),
                  Icons.format_list_bulleted_rounded,
                  onBulletList,
                  selected: isBulletList,
                  group: 'paragraph',
                  assetPath: WordEditorAssets.toolbar('edit-bulleted-list'),
                ),
                action(
                  'numbers',
                  w.wordUi('numberedList'),
                  Icons.format_list_numbered_rounded,
                  onNumberedList,
                  selected: isNumberedList,
                  group: 'paragraph',
                  assetPath: WordEditorAssets.toolbar('edit-numbered-list'),
                ),
                action(
                  'indent-less',
                  w.wordUi('decreaseIndent'),
                  Icons.format_indent_decrease_rounded,
                  onIndentDecrease,
                  group: 'paragraph',
                  assetPath: WordEditorAssets.toolbar('edit-decrease-indent'),
                ),
                action(
                  'indent-more',
                  w.wordUi('increaseIndent'),
                  Icons.format_indent_increase_rounded,
                  onIndentIncrease,
                  group: 'paragraph',
                  assetPath: WordEditorAssets.toolbar('edit-increase-indent'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Toolbar for "Chèn" mode (word_insert.jpg).
class WordInsertToolbar extends StatelessWidget {
  const WordInsertToolbar({
    super.key,
    required this.onInsertImage,
    required this.onInsertCamera,
    this.onInsertPageBreak,
    this.enabled = true,
    this.hasSelectedImage = false,
    this.isInTable = false,
    this.onReplaceImage,
    this.onResizeImage,
    this.onInsertTable,
    this.onTableAction,
    this.onTableMenuOpened,
    this.onTableMenuCancelled,
  });

  final VoidCallback onInsertImage;
  final VoidCallback? onInsertCamera;
  final VoidCallback? onInsertPageBreak;
  final bool enabled;
  final bool hasSelectedImage;
  final bool isInTable;
  final VoidCallback? onReplaceImage;
  final VoidCallback? onResizeImage;
  final VoidCallback? onInsertTable;
  final ValueChanged<String>? onTableAction;
  final VoidCallback? onTableMenuOpened;
  final VoidCallback? onTableMenuCancelled;

  @override
  Widget build(BuildContext context) {
    final l = WordLocalizations.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 72),
      decoration: BoxDecoration(
        color: OfficeAppColors.of(context).editorChrome,
        border: Border(
          bottom: BorderSide(color: OfficeAppColors.of(context).editorDivider),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _buildItem(
              icon: Icons.insert_page_break_rounded,
              label: reviewStrings(context).wordPageBreak,
              onTap: enabled ? onInsertPageBreak : null,
            ),
            _buildItem(
              icon: Icons.image_rounded,
              label: l.wordMedia('insertImage'),
              onTap: enabled ? onInsertImage : null,
              assetPath: WordEditorAssets.toolbar('insert-image'),
            ),
            const SizedBox(width: 32),
            _buildItem(
              icon: Icons.camera_alt_rounded,
              label: l.wordMedia('camera'),
              onTap: enabled ? onInsertCamera : null,
              assetPath: WordEditorAssets.toolbar('insert-camera'),
            ),
            _buildItem(
              icon: Icons.find_replace_rounded,
              label: l.wordMedia('replaceImage'),
              onTap: enabled && hasSelectedImage ? onReplaceImage : null,
            ),
            _buildItem(
              icon: Icons.photo_size_select_large_rounded,
              label: l.wordMedia('resizeImage'),
              onTap: enabled && hasSelectedImage ? onResizeImage : null,
            ),
            _buildItem(
              icon: Icons.table_chart_rounded,
              label: l.wordMedia('insertTable'),
              onTap: enabled ? onInsertTable : null,
            ),
            wordPopupContent(
              context,
              (context) => PopupMenuButton<int>(
                enabled: enabled && isInTable,
                onOpened: onTableMenuOpened,
                onCanceled: onTableMenuCancelled,
                onSelected: (index) =>
                    onTableAction?.call(wordTableActions[index]),
                itemBuilder: (_) => [
                  for (var index = 0; index < wordTableActions.length; index++)
                    PopupMenuItem(
                      value: index,
                      child: Text(l.wordMedia(wordTableActions[index])),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIconifyMaterial(
                        Icons.table_rows_rounded,
                        color: enabled && isInTable
                            ? Colors.grey.shade700
                            : Colors.grey.shade400,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l.wordMedia('tableActions'),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildItem({
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
    String? assetPath,
  }) {
    return EditorActionButton(
      action: EditorActionView(
        id: 'word-insert-${icon.codePoint}',
        label: label,
        icon: icon,
        onPressed: onTap,
        assetPath: assetPath,
      ),
    );
  }
}

/// Toolbar for "Vẽ" mode (word_draw.jpg).

export 'word_drawing_overlay.dart';
export 'package:document_app/engines/docx/src/drawing/word_drawing_model.dart';
import 'dart:math' as math;
import 'package:document_app/design_system/design_system.dart';
import '../l10n/app_localizations.dart';
import '../l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:document_app/engines/docx/engine_docx.dart'
    show wordTableActions;
import '../l10n/word_localizations.dart';
import 'word_popup_theme.dart';
import 'word_review_panel.dart' show reviewStrings;

class WordAppBar extends StatelessWidget implements PreferredSizeWidget {
  const WordAppBar({
    super.key,
    required this.mode,
    this.modes = const ['Edit', 'Insert', 'Draw', 'Review'],
    required this.onBack,
    required this.canUndo,
    required this.canRedo,
    required this.onUndo,
    required this.onRedo,
    this.onSelectMode,
    this.onModeChanged,
    required this.onToggleFit,
    required this.onMore,
    required this.documentName,
    required this.hasUnsavedChanges,
    this.isSaving = false,
    this.textScale = 1,
    this.isEditingBlocked = false,
  });

  final String mode;
  final List<String> modes;
  final VoidCallback onBack;
  final bool canUndo;
  final bool canRedo;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final VoidCallback? onSelectMode;
  final ValueChanged<String>? onModeChanged;
  final VoidCallback onToggleFit;
  final VoidCallback onMore;
  final String documentName;
  final bool hasUnsavedChanges;
  final bool isSaving;
  final double textScale;
  final bool isEditingBlocked;

  @override
  Size get preferredSize =>
      Size.fromHeight(EditorChromeHeader.height(textScale));

  static IconData modeIcon(String m) => switch (m) {
    'Edit' => Icons.edit_rounded,
    'Insert' => Icons.add_circle_outline_rounded,
    'Draw' => Icons.brush_rounded,
    'Review' => Icons.rate_review_rounded,
    _ => Icons.widgets_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final strings = WordLocalizations.of(context);
    final l =
        Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        AppLocalizationsEn();
    return EditorChromeHeader(
      family: DocumentSemanticColor.word,
      textScale: textScale,
      documentName: documentName,
      status: hasUnsavedChanges ? l.unsavedChanges : l.savedLocally,
      doneLabel: l.done,
      undoLabel: l.editorUndo,
      redoLabel: l.editorRedo,
      moreLabel: l.more,
      viewLabel: strings.wordUi('viewMode'),
      busy: isSaving,
      onDone: onBack,
      onUndo: canUndo && !isEditingBlocked ? onUndo : null,
      onRedo: canRedo && !isEditingBlocked ? onRedo : null,
      onView: isEditingBlocked ? null : onToggleFit,
      onMore: onMore,
      modePicker: EditorModePicker<String>(
        value: mode,
        values: modes,
        label: strings.wordMode,
        tooltip: strings.wordUi('chooseMode'),
        onChanged: isSaving || isEditingBlocked ? null : onModeChanged,
      ),
    );
  }
}

/// The anchored popup menu shown when tapping `...` in top right (word_menu_1.jpg).
class WordMoreMenu extends StatelessWidget {
  const WordMoreMenu({super.key, required this.onAction});

  final ValueChanged<String> onAction;

  static Future<String?> show(BuildContext context) {
    return showGeneralDialog<String>(
      context: context,
      requestFocus: false,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black.withValues(alpha: 0.15),
      transitionDuration: AppMotion.resolve(context, AppMotion.enter),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        final top =
            MediaQuery.of(dialogContext).padding.top + kToolbarHeight - 4;
        return Stack(
          children: [
            Positioned(
              top: top,
              right: 12,
              child: Material(
                color: Colors.transparent,
                child: WordMoreMenu(
                  onAction: (action) => Navigator.pop(dialogContext, action),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = WordLocalizations.of(context);
    return Container(
      width: 236,
      constraints: BoxConstraints(
        maxHeight:
            (MediaQuery.sizeOf(context).height -
                    MediaQuery.viewInsetsOf(context).bottom -
                    MediaQuery.paddingOf(context).top -
                    kToolbarHeight -
                    16)
                .clamp(0.0, 560.0)
                .toDouble(),
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: AppRadius.menu,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildItem(
              context,
              strings.wordUi('viewMode'),
              Icons.fit_screen_rounded,
              'view',
            ),
            _divider(),
            _buildItem(
              context,
              strings.wordUi('save'),
              Icons.file_download_rounded,
              'save',
            ),
            _divider(),
            _buildItem(
              context,
              strings.wordUi('saveAs'),
              Icons.file_upload_rounded,
              'saveAs',
            ),
            _divider(),
            _buildItem(
              context,
              strings.wordUi('convertPdf'),
              Icons.picture_as_pdf_rounded,
              'convert',
            ),
            _divider(),
            _buildItem(
              context,
              strings.wordUi('goToPage'),
              Icons.login_rounded,
              'page',
            ),
            _divider(),
            _buildItem(
              context,
              strings.wordUi('print'),
              Icons.print_rounded,
              'print',
            ),
            _divider(),
            _buildItem(
              context,
              strings.wordMedia('downloadDocx'),
              Icons.download_rounded,
              'download',
            ),
            _divider(),
            _buildItem(
              context,
              strings.wordUi('share'),
              Icons.ios_share_rounded,
              'share',
            ),
            _divider(),
            _buildItem(
              context,
              strings.wordUi('fileInfo'),
              Icons.info_outline_rounded,
              'info',
            ),
            _divider(),
            _buildItem(
              context,
              strings.wordUi('delete'),
              Icons.delete_outline_rounded,
              'delete',
              isDestructive: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _divider() =>
      const Divider(height: 1, thickness: 0.5, color: Color(0xFFEEEEEE));

  Widget _buildItem(
    BuildContext context,
    String title,
    IconData icon,
    String value, {
    bool isDestructive = false,
  }) {
    return EditorMenuRow(
      label: title,
      icon: icon,
      destructive: isDestructive,
      onTap: () => onAction(value),
    );
  }
}

/// 2-row formatting toolbar for "Chỉnh sửa" mode (word_edit.jpg, word_edit_2.jpg).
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
    }) => EditorActionView(
      id: 'word-$id',
      label: label,
      icon: icon,
      onPressed: callback,
      selected: selected,
      group: group,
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
                  group: 'clipboard',
                ),
                action(
                  'copy',
                  l.editorCopy,
                  Icons.copy_rounded,
                  onCopy,
                  group: 'clipboard',
                ),
                action(
                  'paste',
                  l.editorPaste,
                  Icons.content_paste_rounded,
                  onPaste,
                  group: 'clipboard',
                ),
                action(
                  'delete',
                  l.delete,
                  Icons.delete_outline_rounded,
                  onDelete,
                  group: 'clipboard',
                ),
                action(
                  'bold',
                  l.editorBold,
                  Icons.format_bold_rounded,
                  onToggleBold,
                  selected: isBold,
                ),
                action(
                  'italic',
                  l.editorItalic,
                  Icons.format_italic_rounded,
                  onToggleItalic,
                  selected: isItalic,
                ),
                action(
                  'underline',
                  l.editorUnderline,
                  Icons.format_underlined_rounded,
                  onToggleUnderline,
                  selected: isUnderlined,
                ),
                action(
                  'strike',
                  l.editorStrike,
                  Icons.strikethrough_s_rounded,
                  onToggleStrikethrough,
                  selected: isStrikethrough,
                ),
                action(
                  'color',
                  l.editorTextColor,
                  Icons.format_color_text_rounded,
                  onFontColorTap,
                ),
                action(
                  'highlight',
                  l.editorFillColor,
                  Icons.format_color_fill_rounded,
                  onHighlightColorTap,
                ),
                action(
                  'left',
                  l.editorAlignLeft,
                  Icons.format_align_left_rounded,
                  () => onAlignmentChanged('left'),
                  selected: alignment == 'left',
                  group: 'alignment',
                ),
                action(
                  'center',
                  l.editorAlignCenter,
                  Icons.format_align_center_rounded,
                  () => onAlignmentChanged('center'),
                  selected: alignment == 'center',
                  group: 'alignment',
                ),
                action(
                  'right',
                  l.editorAlignRight,
                  Icons.format_align_right_rounded,
                  () => onAlignmentChanged('right'),
                  selected: alignment == 'right',
                  group: 'alignment',
                ),
                action(
                  'justify',
                  l.editorAlignMiddle,
                  Icons.format_align_justify_rounded,
                  () => onAlignmentChanged('both'),
                  selected: alignment == 'both',
                  group: 'alignment',
                ),
                action(
                  'bullets',
                  w.wordUi('bulletList'),
                  Icons.format_list_bulleted_rounded,
                  onBulletList,
                  selected: isBulletList,
                  group: 'paragraph',
                ),
                action(
                  'numbers',
                  w.wordUi('numberedList'),
                  Icons.format_list_numbered_rounded,
                  onNumberedList,
                  selected: isNumberedList,
                  group: 'paragraph',
                ),
                action(
                  'indent-less',
                  w.wordUi('decreaseIndent'),
                  Icons.format_indent_decrease_rounded,
                  onIndentDecrease,
                  group: 'paragraph',
                ),
                action(
                  'indent-more',
                  w.wordUi('increaseIndent'),
                  Icons.format_indent_increase_rounded,
                  onIndentIncrease,
                  group: 'paragraph',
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
            ),
            const SizedBox(width: 32),
            _buildItem(
              icon: Icons.camera_alt_rounded,
              label: l.wordMedia('camera'),
              onTap: enabled ? onInsertCamera : null,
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
                      Icon(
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
  }) {
    return EditorActionButton(
      action: EditorActionView(
        id: 'word-insert-${icon.codePoint}',
        label: label,
        icon: icon,
        onPressed: onTap,
      ),
    );
  }
}

/// Toolbar for "Vẽ" mode (word_draw.jpg).
class WordDrawToolbar extends StatelessWidget {
  const WordDrawToolbar({
    super.key,
    required this.isDrawingEnabled,
    required this.drawColor,
    required this.strokeWidth,
    required this.onToggleDraw,
    required this.onColorTap,
    required this.onThicknessTap,
    required this.onClear,
    this.onInsert,
    this.onDelete,
  });

  final bool isDrawingEnabled;
  final Color drawColor;
  final double strokeWidth;
  final VoidCallback onToggleDraw;
  final VoidCallback onColorTap;
  final VoidCallback onThicknessTap;
  final VoidCallback onClear;
  final VoidCallback? onInsert, onDelete;

  @override
  Widget build(BuildContext context) {
    final strings = WordLocalizations.of(context);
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
            TextButton.icon(
              onPressed: onInsert,
              icon: const Icon(Icons.add_photo_alternate_rounded),
              label: Text(strings.wordMedia('insertDrawing')),
            ),
            const SizedBox(width: 12),
            InkWell(
              onTap: onToggleDraw,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _WordCompactSwitch(value: isDrawingEnabled),
                    const SizedBox(height: 4),
                    Text(
                      strings.wordUi('draw'),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 24),
            InkWell(
              onTap: onColorTap,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: drawColor,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.black12, width: 1.5),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      strings.wordUi('color'),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF757575),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 24),
            InkWell(
              onTap: onThicknessTap,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.gesture_rounded,
                      size: 22,
                      color: Color(0xFF757575),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      strings.wordUi('thickness'),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF757575),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 20),
            Container(width: 1, height: 28, color: const Color(0xFFE0E0E0)),
            const SizedBox(width: 20),
            IconButton(
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline_rounded),
              tooltip: strings.wordMedia('deleteDrawing'),
            ),
            InkWell(
              onTap: onClear,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.delete_outline_rounded,
                      size: 24,
                      color: Colors.black87,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      strings.wordMedia('clearDrawings'),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact switch pill with circle thumb showing 'x' when OFF (word_draw.jpg, word_evaluate.jpg).
class _WordCompactSwitch extends StatelessWidget {
  const _WordCompactSwitch({required this.value});

  final bool value;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 20,
      decoration: BoxDecoration(
        color: value ? const Color(0xFF2563EB) : const Color(0xFFE0E0E0),
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.all(2),
      alignment: value ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        width: 16,
        height: 16,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: value
            ? const Icon(
                Icons.check_rounded,
                size: 10,
                color: Color(0xFF2563EB),
              )
            : const Icon(
                Icons.close_rounded,
                size: 10,
                color: Color(0xFF9E9E9E),
              ),
      ),
    );
  }
}

/// Toolbar for "Đánh giá" mode (word_evaluate.jpg, word_evaluate_2.jpg).
class WordReviewToolbar extends StatelessWidget {
  const WordReviewToolbar({
    super.key,
    required this.trackChanges,
    required this.showChanges,
    required this.onToggleTrackChanges,
    required this.onToggleShowChanges,
    required this.onAccept,
    required this.onReject,
    required this.onComment,
    required this.onPrevious,
    required this.onNext,
    required this.onAuthor,
    this.hasSelection = false,
    this.hasChanges = false,
    this.hasComments = false,
    this.onPreviousChange,
    this.onNextChange,
    this.onAcceptAll,
    this.onRejectAll,
    this.onMarkupMode,
    this.markupMode = 'review',
  });

  final ValueChanged<String>? onMarkupMode;
  final String markupMode;
  final bool hasSelection, hasChanges, hasComments;
  final VoidCallback? onPreviousChange, onNextChange, onAcceptAll, onRejectAll;
  final bool trackChanges;
  final bool showChanges;
  final VoidCallback onToggleTrackChanges;
  final VoidCallback onToggleShowChanges;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final VoidCallback onComment;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onAuthor;

  @override
  Widget build(BuildContext context) {
    final strings = reviewStrings(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 72),
      decoration: BoxDecoration(
        color: OfficeAppColors.of(context).editorChrome,
        border: Border(
          bottom: BorderSide(color: OfficeAppColors.of(context).editorDivider),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            // Theo dõi thay đổi
            _buildToggleItem(
              label: strings.reviewTrack,
              value: trackChanges,
              onTap: onToggleTrackChanges,
            ),
            const SizedBox(width: 20),
            // Hiện Thay Đổi
            _buildToggleItem(
              label: strings.reviewShow,
              value: showChanges,
              onTap: onToggleShowChanges,
            ),
            const SizedBox(width: 20),
            if (onMarkupMode != null) ...[
              PopupMenuButton<String>(
                initialValue: markupMode,
                tooltip: strings.reviewMarkupMode,
                onSelected: onMarkupMode,
                itemBuilder: (_) => [
                  CheckedPopupMenuItem(
                    value: 'review',
                    checked: markupMode == 'review',
                    child: Text(strings.reviewAllMarkup),
                  ),
                  CheckedPopupMenuItem(
                    value: 'final',
                    checked: markupMode == 'final',
                    child: Text(strings.reviewNoMarkup),
                  ),
                  CheckedPopupMenuItem(
                    value: 'original',
                    checked: markupMode == 'original',
                    child: Text(strings.reviewOriginal),
                  ),
                ],
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.visibility_rounded, size: 22),
                    Text(switch (markupMode) {
                      'original' => strings.reviewOriginal,
                      'final' => strings.reviewNoMarkup,
                      _ => strings.reviewAllMarkup,
                    }, style: const TextStyle(fontSize: 10.5)),
                  ],
                ),
              ),
              const SizedBox(width: 20),
            ],
            // Chấp nhận
            _buildActionItem(
              customWidget: Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(
                  color: Color(0xFF81C784),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  size: 14,
                  color: Colors.white,
                ),
              ),
              label: strings.reviewAccept,
              onTap: hasSelection ? onAccept : null,
            ),
            const SizedBox(width: 20),
            // Từ chối
            _buildActionItem(
              customWidget: Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(
                  color: Color(0xFFE57373),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: Colors.white,
                ),
              ),
              label: strings.reviewReject,
              onTap: hasSelection ? onReject : null,
            ),
            const SizedBox(width: 16),
            _vDivider(),
            const SizedBox(width: 16),
            _buildActionItem(
              icon: Icons.skip_previous_rounded,
              label: strings.reviewPreviousChange,
              onTap: hasChanges ? onPreviousChange : null,
            ),
            const SizedBox(width: 20),
            _buildActionItem(
              icon: Icons.skip_next_rounded,
              label: strings.reviewNextChange,
              onTap: hasChanges ? onNextChange : null,
            ),
            const SizedBox(width: 20),
            _buildActionItem(
              icon: Icons.done_all_rounded,
              label: strings.reviewAcceptAll,
              onTap: hasChanges ? onAcceptAll : null,
            ),
            const SizedBox(width: 20),
            _buildActionItem(
              icon: Icons.remove_done_rounded,
              label: strings.reviewRejectAll,
              onTap: hasChanges ? onRejectAll : null,
            ),
            const SizedBox(width: 20),
            // Bình luận
            _buildActionItem(
              icon: Icons.add_comment_rounded,
              label: strings.reviewComment,
              onTap: onComment,
            ),
            const SizedBox(width: 20),
            // Trước
            _buildActionItem(
              icon: Icons.chat_bubble_outline_rounded,
              label: strings.reviewPrevious,
              onTap: hasComments ? onPrevious : null,
            ),
            const SizedBox(width: 20),
            // Tiếp theo
            _buildActionItem(
              icon: Icons.chat_bubble_outline_rounded,
              label: strings.reviewNext,
              onTap: hasComments ? onNext : null,
            ),
            const SizedBox(width: 16),
            _vDivider(),
            const SizedBox(width: 16),
            // Tác giả
            _buildActionItem(
              icon: Icons.person_outline_rounded,
              label: strings.reviewAuthor,
              iconColor: Colors.black87,
              textColor: Colors.black87,
              onTap: onAuthor,
            ),
          ],
        ),
      ),
    );
  }

  Widget _vDivider() =>
      Container(width: 1, height: 32, color: const Color(0xFFE0E0E0));

  Widget _buildToggleItem({
    required String label,
    required bool value,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _WordCompactSwitch(value: value),
            const SizedBox(height: 3),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 10.5,
                color: Colors.black87,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionItem({
    IconData? icon,
    Widget? customWidget,
    required String label,
    Color iconColor = const Color(0xFF9E9E9E),
    Color textColor = const Color(0xFF9E9E9E),
    required VoidCallback? onTap,
  }) {
    return EditorActionButton(
      action: EditorActionView(
        id: 'word-review-${icon?.codePoint ?? label}',
        label: label,
        icon: icon ?? Icons.check_circle_outline_rounded,
        onPressed: onTap,
      ),
    );
  }
}

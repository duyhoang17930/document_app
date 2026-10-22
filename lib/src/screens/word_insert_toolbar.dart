import 'package:flutter/material.dart';
import 'word_ui_tokens.dart';
import '../l10n/word_localizations.dart';
import 'package:document_app/engines/docx/engine_docx.dart'
    show wordTableActions;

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
    Widget button(String label, IconData icon, VoidCallback? action) =>
        TextButton.icon(
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            shape: const RoundedRectangleBorder(borderRadius: WordUi.radius),
          ),
          onPressed: enabled ? action : null,
          icon: Icon(icon, size: 22),
          label: Text(label),
        );
    return Material(
      color: WordUi.surface(context),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            button(
              wordStrings(context).wordPageBreak,
              Icons.insert_page_break_outlined,
              onInsertPageBreak,
            ),
            button(
              l.wordMedia('insertImage'),
              Icons.image_outlined,
              onInsertImage,
            ),
            if (onInsertCamera != null)
              button(
                l.wordMedia('camera'),
                Icons.camera_alt_outlined,
                onInsertCamera,
              ),
            button(
              l.wordMedia('replaceImage'),
              Icons.find_replace_rounded,
              hasSelectedImage ? onReplaceImage : null,
            ),
            button(
              l.wordMedia('resizeImage'),
              Icons.photo_size_select_large_outlined,
              hasSelectedImage ? onResizeImage : null,
            ),
            button(
              l.wordMedia('insertTable'),
              Icons.table_chart_outlined,
              onInsertTable,
            ),
            PopupMenuButton<int>(
              enabled: enabled && isInTable,
              tooltip: l.wordMedia('tableActions'),
              onOpened: onTableMenuOpened,
              onCanceled: onTableMenuCancelled,
              onSelected: (index) =>
                  onTableAction?.call(wordTableActions[index]),
              itemBuilder: (_) => [
                for (var i = 0; i < wordTableActions.length; i++)
                  PopupMenuItem(
                    value: i,
                    child: Text(l.wordMedia(wordTableActions[i])),
                  ),
              ],
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  l.wordMedia('tableActions'),
                  style: TextStyle(
                    color: enabled && isInTable ? WordUi.blue : Colors.grey,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

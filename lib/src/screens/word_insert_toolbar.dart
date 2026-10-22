import 'package:flutter/material.dart';
import 'word_ui_tokens.dart';
import 'word_ribbon.dart';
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
    final l = WordLocalizations.of(context), s = wordStrings(context);
    Widget button(String label, String asset, VoidCallback? action) =>
        WordRibbonAction(
          label: label,
          asset: asset,
          onPressed: enabled ? action : null,
        );
    return WordRibbon(
      children: [
        button(l.wordMedia('insertImage'), 'insert-image', onInsertImage),
        button(l.wordMedia('camera'), 'insert-camera', onInsertCamera),
        SizedBox(width: (MediaQuery.sizeOf(context).width - 146).clamp(0, 900)),
        button(s.wordPageBreak, 'edit-duplicate', onInsertPageBreak),
        button(l.wordMedia('insertTable'), 'edit-duplicate', onInsertTable),
        if (hasSelectedImage) ...[
          button(l.wordMedia('replaceImage'), 'insert-image', onReplaceImage),
          button(l.wordMedia('resizeImage'), 'insert-image', onResizeImage),
        ],
        if (isInTable)
          PopupMenuButton<int>(
            enabled: enabled,
            tooltip: l.wordMedia('tableActions'),
            onOpened: onTableMenuOpened,
            onCanceled: onTableMenuCancelled,
            onSelected: (index) => onTableAction?.call(wordTableActions[index]),
            itemBuilder: (_) => [
              for (var i = 0; i < wordTableActions.length; i++)
                PopupMenuItem(
                  value: i,
                  child: Text(l.wordMedia(wordTableActions[i])),
                ),
            ],
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(l.wordMedia('tableActions'), style: wordRibbonText),
            ),
          ),
      ],
    );
  }
}

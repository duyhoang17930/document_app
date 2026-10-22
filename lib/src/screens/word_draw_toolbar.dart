import 'package:flutter/material.dart';
import 'word_ui_tokens.dart';
import '../l10n/word_localizations.dart';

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
  final VoidCallback? onClear;
  final VoidCallback? onInsert, onDelete;

  @override
  Widget build(BuildContext context) {
    final l = WordLocalizations.of(context), s = wordStrings(context);
    return Material(
      color: WordUi.surface(context),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            TextButton.icon(
              onPressed: onInsert,
              icon: const Icon(Icons.check_rounded),
              label: Text(s.wordDone),
            ),
            FilterChip(
              label: Text(s.wordDraw),
              selected: isDrawingEnabled,
              avatar: const Icon(Icons.draw_outlined, size: 22),
              onSelected: (_) => onToggleDraw(),
              selectedColor: WordUi.selected,
            ),
            TextButton.icon(
              onPressed: onColorTap,
              icon: Icon(Icons.color_lens_outlined, color: drawColor),
              label: Text(s.wordFontColor),
            ),
            TextButton.icon(
              onPressed: onThicknessTap,
              icon: const Icon(Icons.line_weight_rounded),
              label: Text('${strokeWidth.toStringAsFixed(1)} px'),
            ),
            IconButton(
              onPressed: onDelete,
              tooltip: l.wordMedia('deleteDrawing'),
              icon: const Icon(Icons.delete_outline_rounded),
            ),
            TextButton.icon(
              onPressed: onClear,
              icon: const Icon(Icons.layers_clear_outlined),
              label: Text(l.wordMedia('clearDrawings')),
            ),
          ],
        ),
      ),
    );
  }
}

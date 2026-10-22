import 'package:flutter/material.dart';
import 'word_ui_tokens.dart';
import 'word_ribbon.dart';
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
    return WordRibbon(
      children: [
        WordRibbonAction(
          label: s.wordDraw,
          onPressed: onToggleDraw,
          selected: isDrawingEnabled,
          icon: WordRibbonToggle(
            value: isDrawingEnabled,
            onChanged: onToggleDraw,
          ),
        ),
        WordRibbonAction(
          label: l.wordDrawColors,
          onPressed: isDrawingEnabled ? onColorTap : null,
          icon: Container(
            width: 23,
            height: 23,
            decoration: BoxDecoration(
              color: drawColor,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .12),
                  blurRadius: 2,
                ),
              ],
            ),
          ),
        ),
        WordRibbonAction(
          label: l.wordDrawThickness,
          asset: 'draw-thickness',
          onPressed: isDrawingEnabled ? onThicknessTap : null,
        ),
        const WordRibbonDivider(),
        WordRibbonAction(
          label: s.wordDelete,
          asset: 'draw-delete',
          onPressed: onDelete ?? onClear,
        ),
        if (onDelete != null && onClear != null)
          WordRibbonAction(
            label: l.wordMedia('clearDrawings'),
            asset: 'draw-delete',
            onPressed: onClear,
          ),
      ],
    );
  }
}

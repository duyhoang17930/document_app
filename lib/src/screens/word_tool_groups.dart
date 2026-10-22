import 'package:flutter/material.dart';
import 'word_ui_tokens.dart';
import 'word_app_bar.dart';

class WordToolGroups extends StatelessWidget {
  const WordToolGroups({
    super.key,
    required this.mode,
    required this.onChanged,
    this.onUndo,
    this.onRedo,
    this.enabled = true,
  });
  final String mode;
  final ValueChanged<String> onChanged;
  final VoidCallback? onUndo, onRedo;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final s = wordStrings(context);
    return Material(
      color: WordUi.surface(context),
      child: Row(
        children: [
          IconButton(
            tooltip: s.wordUndo,
            onPressed: enabled ? onUndo : null,
            icon: const Icon(Icons.undo_rounded),
          ),
          IconButton(
            tooltip: s.wordRedo,
            onPressed: enabled ? onRedo : null,
            icon: const Icon(Icons.redo_rounded),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final entry in [
                    ('Edit', s.wordText),
                    ('Paragraph', s.wordParagraph),
                    ('Insert', s.wordInsert),
                    ('Draw', s.wordDraw),
                    ('Review', s.wordReview),
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        key: ValueKey('word-group-${entry.$1}'),
                        label: Text(entry.$2),
                        labelStyle: TextStyle(
                          color: mode == entry.$1 ? WordUi.blue : null,
                        ),
                        selected: mode == entry.$1,
                        onSelected: enabled ? (_) => onChanged(entry.$1) : null,
                        selectedColor: WordUi.selected,
                        showCheckmark: false,
                        avatar: Icon(
                          WordAppBar.modeIcon(entry.$1),
                          size: 20,
                          color: mode == entry.$1 ? WordUi.blue : null,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

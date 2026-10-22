import 'package:flutter/material.dart';
import 'word_ui_tokens.dart';
import '../l10n/word_localizations.dart';
import 'word_asset_icon.dart';
import 'word_ribbon.dart';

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
            icon: const WordAssetIcon('word_editor/toolbar/topbar-undo'),
          ),
          IconButton(
            tooltip: s.wordRedo,
            onPressed: enabled ? onRedo : null,
            icon: const WordAssetIcon('word_editor/toolbar/topbar-redo'),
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
                          color: mode == entry.$1
                              ? WordUi.blueColor(context)
                              : null,
                        ),
                        selected: mode == entry.$1,
                        onSelected: enabled ? (_) => onChanged(entry.$1) : null,
                        selectedColor: WordUi.selectedColor(context),
                        showCheckmark: false,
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

class WordModeSelector extends StatelessWidget {
  const WordModeSelector({
    super.key,
    required this.mode,
    required this.onChanged,
    this.modes = const ['Edit', 'Insert', 'Draw', 'Review'],
    this.enabled = true,
  });
  final String mode;
  final List<String> modes;
  final bool enabled;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) {
    final l = WordLocalizations.of(context), s = wordStrings(context);
    String label(String value) => switch (value) {
      'Edit' => l.wordEditLabel,
      'Paragraph' => s.wordParagraph,
      'Insert' => s.wordInsert,
      'Draw' => s.wordDraw,
      'Review' => l.wordReviewLabel,
      _ => value,
    };
    return PopupMenuButton<String>(
      key: const ValueKey('word-mode-selector'),
      enabled: enabled,
      tooltip: l.wordSelectMode,
      initialValue: mode,
      onSelected: onChanged,
      color: WordUi.surface(context),
      iconColor: Theme.of(context).colorScheme.onSurface,
      itemBuilder: (_) => [
        for (final value in modes)
          PopupMenuItem(
            key: ValueKey('word-group-$value'),
            value: value,
            child: Text(
              label(value),
              style: wordRibbonText.copyWith(fontSize: 14),
            ),
          ),
      ],
      child: Container(
        constraints: const BoxConstraints(minHeight: 30),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        decoration: BoxDecoration(
          color: WordUi.surface(context),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label(mode),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: wordRibbonText.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 5),
            WordAssetIcon(
              'word_editor/toolbar/topbar-mode-chevron',
              size: 14,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart';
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
    return InkWell(
      key: const ValueKey('word-mode-selector'),
      onTap: enabled
          ? () async {
              final selected = await showModalBottomSheet<String>(
                context: context,
                isScrollControlled: true,
                showDragHandle: true,
                backgroundColor: Theme.of(
                  context,
                ).colorScheme.surfaceContainerLow,
                barrierColor: Colors.black.withValues(alpha: .32),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
                ),
                clipBehavior: Clip.antiAlias,
                sheetAnimationStyle: AppMotion.sheet(context),
                builder: (sheetContext) {
                  final colors = Theme.of(sheetContext).colorScheme;
                  return SafeArea(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(sheetContext).height * .85,
                      ),
                      child: SingleChildScrollView(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(bottom: 22),
                                child: Text(
                                  l.wordToolsTitle,
                                  style: Theme.of(sheetContext)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                              Material(
                                color: colors.surface,
                                borderRadius: BorderRadius.circular(24),
                                clipBehavior: Clip.antiAlias,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (
                                      var index = 0;
                                      index < modes.length;
                                      index++
                                    ) ...[
                                      if (index > 0)
                                        Divider(
                                          height: 1,
                                          thickness: 1,
                                          indent: 24,
                                          endIndent: 24,
                                          color: colors.outlineVariant
                                              .withValues(alpha: .35),
                                        ),
                                      ListTile(
                                        key: ValueKey(
                                          'word-group-${modes[index]}',
                                        ),
                                        minVerticalPadding: 12,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 24,
                                            ),
                                        leading: Icon(
                                          _wordModeIcon(modes[index]),
                                          size: 26,
                                        ),
                                        title: Text(
                                          label(modes[index]),
                                          style: Theme.of(
                                            sheetContext,
                                          ).textTheme.titleMedium,
                                        ),
                                        trailing: modes[index] == mode
                                            ? Icon(
                                                Icons.check_rounded,
                                                color: colors.primary,
                                                size: 28,
                                              )
                                            : const SizedBox(width: 28),
                                        onTap: () => Navigator.pop(
                                          sheetContext,
                                          modes[index],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              );
              if (selected != null) onChanged(selected);
            }
          : null,
      borderRadius: BorderRadius.circular(24),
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

IconData _wordModeIcon(String mode) => switch (mode) {
  'Edit' => Icons.edit_outlined,
  'Insert' => Icons.add_box_outlined,
  'Paragraph' => Icons.tune_rounded,
  'Draw' => Icons.draw_outlined,
  'Review' => Icons.rate_review_outlined,
  _ => Icons.build_outlined,
};

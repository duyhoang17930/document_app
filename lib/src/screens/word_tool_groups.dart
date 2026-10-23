import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    return Semantics(
      button: true,
      enabled: enabled,
      label: l.wordSelectMode,
      child: Tooltip(
        message: l.wordSelectMode,
        child: InkWell(
          key: const ValueKey('word-mode-selector'),
          borderRadius: BorderRadius.circular(24),
          onTap: !enabled
              ? null
              : () async {
                  FocusManager.instance.primaryFocus?.unfocus();
                  unawaited(
                    SystemChannels.textInput.invokeMethod<void>(
                      'TextInput.hide',
                    ),
                  );
                  final selected = await showModalBottomSheet<String>(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: _modeSheetBackground(context),
                    elevation: 0,
                    barrierColor: Colors.black.withValues(alpha: .32),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(28),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    constraints: BoxConstraints(
                      maxWidth: 600,
                      maxHeight: MediaQuery.sizeOf(context).height * .85,
                    ),
                    sheetAnimationStyle: AnimationStyle(
                      duration: WordUi.motion(context),
                      reverseDuration: WordUi.motion(context),
                    ),
                    builder: (_) =>
                        _WordModeSheet(mode: mode, modes: modes, label: label),
                  );
                  if (context.mounted && selected != null) onChanged(selected);
                },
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
        ),
      ),
    );
  }
}

Color _modeSheetBackground(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? WordUi.surface(context)
    : const Color(0xFFF8F8F8);

class _WordModeSheet extends StatelessWidget {
  const _WordModeSheet({
    required this.mode,
    required this.modes,
    required this.label,
  });

  final String mode;
  final List<String> modes;
  final String Function(String) label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final entries = [
      for (final value in ['Edit', 'Draw', 'Insert', 'Review'])
        if (modes.contains(value)) value,
    ];
    String icon(String value) => switch (value) {
      'Edit' => 'word_editor/view/edit',
      'Draw' => 'word_editor/toolbar/mode-draw',
      'Insert' => 'word_editor/toolbar/mode-insert',
      _ => 'word_editor/toolbar/mode-review',
    };
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 18),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 7, 14, 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 32,
                height: 4,
                decoration: BoxDecoration(
                  color: foreground.withValues(alpha: .09),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 11, bottom: 22),
                child: Text(
                  wordStrings(context).wordTools,
                  style: wordRibbonText.copyWith(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: foreground,
                  ),
                ),
              ),
              Material(
                color: theme.brightness == Brightness.dark
                    ? theme.colorScheme.surfaceContainerHigh
                    : Colors.white,
                borderRadius: BorderRadius.circular(20),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < entries.length; i++) ...[
                      if (i > 0)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Divider(
                            height: 1,
                            thickness: 1,
                            color: foreground.withValues(alpha: .035),
                          ),
                        ),
                      Semantics(
                        selected:
                            entries[i] == mode ||
                            (mode == 'Paragraph' && entries[i] == 'Edit'),
                        child: InkWell(
                          key: ValueKey('word-group-${entries[i]}'),
                          onTap: () => Navigator.pop(context, entries[i]),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 16,
                            ),
                            child: Row(
                              children: [
                                WordAssetIcon(
                                  icon(entries[i]),
                                  size: 20,
                                  color: foreground,
                                ),
                                const SizedBox(width: 20),
                                Expanded(
                                  child: Text(
                                    label(entries[i]),
                                    style: wordRibbonText.copyWith(
                                      fontSize: 16,
                                      color: foreground,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                if (entries[i] == mode ||
                                    (mode == 'Paragraph' &&
                                        entries[i] == 'Edit'))
                                  WordAssetIcon(
                                    'word_editor/toolbar/topbar-check',
                                    size: 20,
                                    color: WordUi.activeColor(context),
                                  )
                                else
                                  const SizedBox(width: 20),
                              ],
                            ),
                          ),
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
    );
  }
}

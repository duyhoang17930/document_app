import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart';
import '../l10n/word_localizations.dart';
import 'word_asset_icon.dart';
import 'word_ui_tokens.dart';

class WordActionBar extends StatelessWidget {
  const WordActionBar({
    super.key,
    required this.readOnly,
    required this.enabled,
    required this.onView,
    required this.onEdit,
    required this.onPrint,
    required this.onShare,
    required this.onMore,
    this.onFullScreen,
  });
  final bool readOnly, enabled;
  final VoidCallback onView, onEdit, onPrint, onShare, onMore;
  final VoidCallback? onFullScreen;

  @override
  Widget build(BuildContext context) {
    final s = wordStrings(context);
    final labels = WordLocalizations.of(context);
    final entries = [
      (
        labels.wordPreview,
        'word_editor/view/preview',
        onView,
        readOnly,
        'word-action-0',
      ),
      (
        labels.wordEditLabel,
        'word_editor/view/edit',
        onEdit,
        !readOnly,
        'word-action-1',
      ),
      (
        labels.wordFullScreen,
        'word_editor/view/fullscreen',
        onFullScreen,
        false,
        'word-action-fullscreen',
      ),
      (
        s.wordPrint,
        'word_editor/menu/menu-print',
        onPrint,
        false,
        'word-action-2',
      ),
    ];
    return Container(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .045),
            blurRadius: 18,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: Material(
        color: WordUi.surface(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.only(top: 1, bottom: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final e in entries)
                  Expanded(
                    child: Semantics(
                      selected: e.$4,
                      button: true,
                      child: Tooltip(
                        message: e.$5 == 'word-action-2'
                            ? s.wordPrintPolicy
                            : e.$1,
                        child: InkWell(
                          key: ValueKey(e.$5),
                          onTap: enabled ? e.$3 : null,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 2,
                              vertical: 6,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                WordAssetIcon(
                                  e.$2,
                                  size: 19,
                                  fitToBounds: true,
                                  color: !enabled
                                      ? Colors.grey
                                      : e.$4
                                      ? WordUi.activeColor(context)
                                      : Theme.of(context).colorScheme.onSurface
                                            .withValues(alpha: .8),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  e.$1,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.textRegular.copyWith(
                                    fontFamily: 'SFProText',
                                    fontSize: 11,
                                    letterSpacing: 0,
                                    color: !enabled
                                        ? Colors.grey
                                        : e.$4
                                        ? WordUi.activeColor(context)
                                        : Theme.of(context)
                                              .colorScheme
                                              .onSurface
                                              .withValues(alpha: .8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

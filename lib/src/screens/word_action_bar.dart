import 'package:flutter/material.dart';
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
  });
  final bool readOnly, enabled;
  final VoidCallback onView, onEdit, onPrint, onShare, onMore;
  @override
  Widget build(BuildContext context) {
    final s = wordStrings(context);
    final entries = [
      (s.wordView, Icons.chrome_reader_mode_outlined, onView, readOnly),
      (s.wordEdit, Icons.edit_outlined, onEdit, !readOnly),
      (s.wordPrint, Icons.print_outlined, onPrint, false),
      (s.wordShare, Icons.ios_share_rounded, onShare, false),
      (s.wordMore, Icons.more_horiz_rounded, onMore, false),
    ];
    return Material(
      color: WordUi.surface(context),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final e in entries)
              Expanded(
                child: Semantics(
                  selected: e.$4,
                  label: e.$1,
                  child: Tooltip(
                    message: e.$2 == Icons.print_outlined
                        ? s.wordPrintPolicy
                        : e.$1,
                    child: InkWell(
                      key: ValueKey('word-action-${entries.indexOf(e)}'),
                      onTap: enabled ? e.$3 : null,
                      borderRadius: WordUi.radius,
                      child: AnimatedContainer(
                        duration: WordUi.motion(context),
                        constraints: const BoxConstraints(minHeight: 64),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: WordUi.radius,
                          color: e.$4 ? WordUi.selected : Colors.transparent,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              e.$2,
                              size: 24,
                              color: enabled ? WordUi.blue : Colors.grey,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              e.$1,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: enabled ? WordUi.blue : Colors.grey,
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
    );
  }
}

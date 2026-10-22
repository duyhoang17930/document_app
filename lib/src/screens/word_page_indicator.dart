import 'package:flutter/material.dart';
import '../l10n/word_localizations.dart';
import 'word_asset_icon.dart';
import 'word_ui_tokens.dart';

class WordPageIndicator extends StatelessWidget {
  const WordPageIndicator({
    super.key,
    required this.current,
    required this.total,
    required this.onTap,
  });

  final int current, total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: WordUi.surface(context),
    elevation: 5,
    shadowColor: Colors.black.withValues(alpha: .12),
    borderRadius: BorderRadius.circular(10),
    child: InkWell(
      key: const ValueKey('word-page-indicator'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const WordAssetIcon('word_editor/view/page-counter', size: 20),
            const SizedBox(width: 7),
            Text(
              WordLocalizations.of(context).wordPageCounter(current, total),
              style: const TextStyle(
                fontFamily: 'SFProText',
                fontSize: 14,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

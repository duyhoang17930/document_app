import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart';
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
    elevation: 2,
    shadowColor: Colors.black.withValues(alpha: .08),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(11),
      side: BorderSide(color: Colors.black.withValues(alpha: .05)),
    ),
    child: InkWell(
      key: const ValueKey('word-page-indicator'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(11),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const WordAssetIcon('word_editor/view/page-counter', size: 18),
            const SizedBox(width: 6),
            Text(
              WordLocalizations.of(context).wordPageCounter(current, total),
              style: AppTypography.textSemibold.copyWith(
                fontFamily: 'SFProText',
                fontSize: 13,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

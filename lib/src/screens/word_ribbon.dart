import 'package:flutter/material.dart';
import 'word_asset_icon.dart';
import 'word_ui_tokens.dart';

const wordRibbonText = TextStyle(
  fontFamily: 'SFProText',
  fontSize: 12,
  height: 1.2,
  letterSpacing: 0,
);

class WordRibbon extends StatelessWidget {
  const WordRibbon({super.key, required this.children, this.height = 84});
  final List<Widget> children;
  final double height;
  @override
  Widget build(BuildContext context) => Material(
    color: WordUi.surface(context),
    child: Container(
      height:
          height +
          (MediaQuery.textScalerOf(context).scale(12) - 12).clamp(0, 24),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFF3F3F3), width: 2)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    ),
  );
}

class WordRibbonDivider extends StatelessWidget {
  const WordRibbonDivider({super.key});
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    child: SizedBox(
      width: 1,
      height: 54,
      child: ColoredBox(color: Color(0xFFE5E5E5)),
    ),
  );
}

class WordRibbonAction extends StatelessWidget {
  const WordRibbonAction({
    super.key,
    required this.label,
    this.asset,
    this.icon,
    this.onPressed,
    this.preserveColors = false,
    this.width = 66,
  });
  final String label;
  final String? asset;
  final Widget? icon;
  final VoidCallback? onPressed;
  final bool preserveColors;
  final double width;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Tooltip(
      message: label.replaceAll('\n', ' '),
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          disabledForegroundColor: const Color(0xFFBFBFBF),
          textStyle: wordRibbonText,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Opacity(
              opacity: onPressed == null ? .4 : 1,
              child:
                  icon ??
                  WordAssetIcon(
                    'word_editor/toolbar/$asset',
                    size: 24,
                    preserveColors: preserveColors,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    ),
  );
}

class WordRibbonToggle extends StatelessWidget {
  const WordRibbonToggle({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final bool value;
  final VoidCallback onChanged;
  @override
  Widget build(BuildContext context) => Semantics(
    toggled: value,
    child: GestureDetector(
      onTap: onChanged,
      child: SizedBox(
        width: 30,
        height: 24,
        child: Center(
          child: value
              ? Container(
                  width: 28,
                  height: 17,
                  decoration: BoxDecoration(
                    color: const Color(0xFF13AF65),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.all(1),
                  child: Container(
                    width: 15,
                    height: 15,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Center(
                      child: WordAssetIcon(
                        'word_editor/toolbar/topbar-check',
                        color: Color(0xFF13AF65),
                        size: 11,
                      ),
                    ),
                  ),
                )
              : const WordAssetIcon(
                  'word_editor/toolbar/draw-toggle-off',
                  size: 30,
                  preserveColors: true,
                ),
        ),
      ),
    ),
  );
}

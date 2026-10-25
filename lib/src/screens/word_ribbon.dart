import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart';
import 'word_asset_icon.dart';
import 'word_ui_tokens.dart';

const wordRibbonText = TextStyle(
  fontFamily: AppTypography.textFamily,
  fontFamilyFallback: AppTypography.fallbackFamilies,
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
      height: _ribbonHeight(context),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: OfficeAppColors.of(context).editorDivider,
            width: 1,
          ),
        ),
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

  double _ribbonHeight(BuildContext context) {
    final scaledLabel = MediaQuery.textScalerOf(context).scale(12);
    // Two-line labels need additional room when the system text size grows.
    return height + ((scaledLabel - 12) * 3).clamp(0.0, 36.0);
  }
}

class WordRibbonDivider extends StatelessWidget {
  const WordRibbonDivider({super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    child: SizedBox(
      width: 1,
      height: 54,
      child: ColoredBox(color: OfficeAppColors.of(context).editorDivider),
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
    this.selected = false,
    this.width = 66,
  });
  final String label;
  final String? asset;
  final Widget? icon;
  final VoidCallback? onPressed;
  final bool preserveColors;
  final bool selected;
  final double width;
  @override
  Widget build(BuildContext context) {
    final bulkAction =
        label.toLowerCase().contains('all') ||
        label.toLowerCase().contains('tất');
    return SizedBox(
      width: width,
      child: EditorActionButton(
        key: key,
        dense: true,
        action: EditorActionView(
          id: 'word-ribbon-${asset ?? 'icon'}-$label',
          label: label,
          icon: switch (asset) {
            'review-accept' when !bulkAction => Icons.check_circle_rounded,
            'review-reject' when !bulkAction => Icons.cancel_rounded,
            _ => Icons.circle_outlined,
          },
          onPressed: onPressed,
          selected: selected,
          assetPath: asset == null
              ? null
              : 'assets/icons/word_editor/toolbar/$asset.svg',
          customIcon: icon,
          labelStyle: wordRibbonText,
        ),
      ),
    );
  }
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

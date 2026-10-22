import 'package:flutter/material.dart';
import 'word_popup_theme.dart';
import 'word_workspace_chrome.dart';
import 'word_asset_icon.dart';

const _fonts = [
  'Aptos',
  'Calibri',
  'Arial',
  'Times New Roman',
  'Roboto',
  'Georgia',
  'Courier New',
];

/// A scrollable font picker presented from the bottom of the editor.
Future<String?> showWordFontMenu(
  BuildContext context, {
  required String selectedFont,
}) {
  final height = (MediaQuery.sizeOf(context).height * .6).clamp(160.0, 440.0);
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    requestFocus: false,
    backgroundColor: Colors.white,
    barrierColor: Colors.black26,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    clipBehavior: Clip.antiAlias,
    sheetAnimationStyle: AnimationStyle(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 150),
      reverseDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 80),
    ),
    builder: (context) => wordPopupContent(
      context,
      (context) => MediaQuery.removeViewInsets(
        context: context,
        removeBottom: true,
        child: _FontMenu(selectedFont: selectedFont, height: height),
      ),
    ),
  );
}

class _FontMenu extends StatefulWidget {
  const _FontMenu({required this.selectedFont, required this.height});

  final String selectedFont;
  final double height;

  @override
  State<_FontMenu> createState() => _FontMenuState();
}

class _FontMenuState extends State<_FontMenu> {
  ScrollController? _scrollController;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_scrollController != null) return;
    final index = _fonts.indexOf(widget.selectedFont);
    final listHeight =
        (widget.height - 76 - MediaQuery.paddingOf(context).bottom).clamp(
          48.0,
          widget.height,
        );
    final maxOffset = (_fonts.length * 48 - listHeight).clamp(
      0.0,
      double.infinity,
    );
    _scrollController = ScrollController(
      initialScrollOffset: (index * 48.0).clamp(0.0, maxOffset),
    );
  }

  @override
  void dispose() {
    _scrollController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const ValueKey('word-font-menu'),
      height: widget.height,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 32,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFE1E1E1),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Text(
                wordStrings(context).wordFont,
                style: const TextStyle(
                  fontFamily: 'SFProText',
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Expanded(
              child: Scrollbar(
                controller: _scrollController,
                thumbVisibility: true,
                child: ListView.builder(
                  key: const ValueKey('word-font-list'),
                  controller: _scrollController,
                  padding: const EdgeInsets.only(bottom: 8),
                  itemExtent: 48,
                  itemCount: _fonts.length,
                  itemBuilder: (context, index) {
                    final font = _fonts[index];
                    return ListTile(
                      key: ValueKey('word-font-$font'),
                      selected: widget.selectedFont == font,
                      selectedColor: WordUi.activeColor(context),
                      selectedTileColor: WordUi.selectedColor(context),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 24,
                      ),
                      title: Text(font, style: TextStyle(fontFamily: font)),
                      trailing: widget.selectedFont == font
                          ? WordAssetIcon(
                              'word_editor/toolbar/topbar-check',
                              color: WordUi.activeColor(context),
                              size: 20,
                            )
                          : null,
                      onTap: () => Navigator.pop(context, font),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

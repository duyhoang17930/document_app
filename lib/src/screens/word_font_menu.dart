import 'package:document_app/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'word_popup_theme.dart';

const _fonts = [
  'Aptos',
  'Calibri',
  'Arial',
  'Times New Roman',
  'Roboto',
  'Georgia',
  'Courier New',
];

/// A scrollable dropdown attached to the font button, above the document.
Future<String?> showWordFontMenu(
  BuildContext context, {
  required GlobalKey anchorKey,
  required String selectedFont,
}) {
  final box = anchorKey.currentContext!.findRenderObject()! as RenderBox;
  final origin = box.localToGlobal(Offset.zero);
  final top = origin.dy + box.size.height + 4;
  return showGeneralDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.transparent,
    transitionDuration: AppMotion.resolve(context, AppMotion.enter),
    pageBuilder: (context, animation, secondaryAnimation) {
      final media = MediaQuery.of(context);
      final width = (media.size.width - media.padding.horizontal - 24).clamp(
        0.0,
        260.0,
      );
      final left = origin.dx.clamp(
        media.padding.left + 12,
        media.size.width - media.padding.right - width - 12,
      );
      final height =
          (media.size.height -
                  media.viewInsets.bottom -
                  media.padding.bottom -
                  top -
                  12)
              .clamp(0.0, 280.0);
      return wordPopupContent(
        context,
        (context) => Stack(
          children: [
            Positioned(
              top: top,
              left: left,
              width: width,
              height: height,
              child: _FontMenu(selectedFont: selectedFont, height: height),
            ),
          ],
        ),
      );
    },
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
  late final ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    final index = _fonts.indexOf(widget.selectedFont);
    final maxOffset = (_fonts.length * 48 - widget.height).clamp(
      0.0,
      double.infinity,
    );
    _scrollController = ScrollController(
      initialScrollOffset: (index * 48.0).clamp(0.0, maxOffset),
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      key: const ValueKey('word-font-menu'),
      color: Theme.of(context).colorScheme.surface,
      elevation: 8,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: Scrollbar(
        controller: _scrollController,
        thumbVisibility: true,
        child: ListView.builder(
          key: const ValueKey('word-font-list'),
          controller: _scrollController,
          padding: EdgeInsets.zero,
          itemExtent: 48,
          itemCount: _fonts.length,
          itemBuilder: (context, index) {
            final font = _fonts[index];
            return ListTile(
              key: ValueKey('word-font-$font'),
              selected: widget.selectedFont == font,
              title: Text(font, style: TextStyle(fontFamily: font)),
              trailing: widget.selectedFont == font
                  ? const AppIconifyMaterial(Icons.check)
                  : null,
              onTap: () => Navigator.pop(context, font),
            );
          },
        ),
      ),
    );
  }
}

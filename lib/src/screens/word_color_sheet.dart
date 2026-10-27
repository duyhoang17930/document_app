import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart';
import '../l10n/app_localizations.dart';
import 'word_popup_theme.dart';
import 'word_ui_tokens.dart';

const fontColorPalette = <Color>[
  Color(0xFF000000),
  Color(0xFF424242),
  Color(0xFF858585),
  Color(0xFFBDBDBD),
  Color(0xFFFFFFFF),
  Color(0xFFF20D17),
  Color(0xFF990000),
  Color(0xFFA52A2A),
  Color(0xFFFF8C00),
  Color(0xFFFFFF00),
  Color(0xFF898900),
  Color(0xFF00E600),
  Color(0xFF078C17),
  Color(0xFF00D9E8),
  Color(0xFF1010EF),
  Color(0xFF17137F),
  Color(0xFFEC00D9),
  Color(0xFF850080),
];

const highlightPalette = <Color>[
  Colors.transparent,
  Color(0xFFFFFF00),
  Color(0xFF00FF00),
  Color(0xFF00FFFF),
  Color(0xFFFF00FF),
  Color(0xFF0000FF),
  Color(0xFFFF0000),
  Color(0xFF000080),
  Color(0xFF008080),
  Color(0xFF008000),
  Color(0xFF800080),
  Color(0xFF800000),
  Color(0xFF808000),
  Color(0xFF808080),
  Color(0xFFC0C0C0),
  Color(0xFF000000),
];

/// Shows single-purpose Font Color picker sheet.
Future<void> showWordFontColorSheet(
  BuildContext context, {
  required Color currentColor,
  required ValueChanged<Color> onColorChanged,
}) {
  final s = wordStrings(context);
  return _showSingleColorPicker(
    context,
    title: s.wordFontColor,
    currentColor: currentColor,
    palette: fontColorPalette,
    allowCustom: true,
    onColorChanged: onColorChanged,
  );
}

/// Shows single-purpose Highlight Color picker sheet.
Future<void> showWordHighlightColorSheet(
  BuildContext context, {
  required Color currentColor,
  required ValueChanged<Color> onColorChanged,
}) {
  final s = wordStrings(context);
  return _showSingleColorPicker(
    context,
    title: s.wordHighlight,
    currentColor: currentColor,
    palette: highlightPalette,
    allowCustom: false,
    onColorChanged: onColorChanged,
  );
}

Future<void> _showSingleColorPicker(
  BuildContext context, {
  required String title,
  required Color currentColor,
  required List<Color> palette,
  required bool allowCustom,
  required ValueChanged<Color> onColorChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    sheetAnimationStyle: AppMotion.sheet(context),
    isScrollControlled: true,
    requestFocus: false,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    barrierColor: Colors.black26,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    clipBehavior: Clip.antiAlias,
    builder: (sheetContext) => wordPopupContent(
      sheetContext,
      (innerContext) => MediaQuery.removeViewInsets(
        context: innerContext,
        removeBottom: true,
        child: _WordColorSheetContent(
          title: title,
          currentColor: currentColor,
          palette: palette,
          allowCustom: allowCustom,
          onColorChanged: onColorChanged,
        ),
      ),
    ),
  );
}

class _WordColorSheetContent extends StatefulWidget {
  const _WordColorSheetContent({
    required this.title,
    required this.currentColor,
    required this.palette,
    required this.allowCustom,
    required this.onColorChanged,
  });

  final String title;
  final Color currentColor;
  final List<Color> palette;
  final bool allowCustom;
  final ValueChanged<Color> onColorChanged;

  @override
  State<_WordColorSheetContent> createState() => _WordColorSheetContentState();
}

class _WordColorSheetContentState extends State<_WordColorSheetContent> {
  late Color _selectedColor;

  @override
  void initState() {
    super.initState();
    _selectedColor = widget.currentColor;
  }

  void _selectAndDismiss(Color color) {
    setState(() => _selectedColor = color);
    widget.onColorChanged(color);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _pickCustomColor() async {
    final l = AppLocalizations.of(context);
    final input = TextEditingController(text: editorColorHex(_selectedColor));
    String? error;
    final selected = await showDialog<Color>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AppDialog(
          title: Text(widget.title),
          content: TextField(
            controller: input,
            autofocus: true,
            decoration: InputDecoration(labelText: '#RRGGBB', errorText: error),
            onSubmitted: (_) {
              final value = input.text.trim().replaceFirst('#', '');
              if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(value)) {
                setDialogState(() => error = l.actionFailed);
                return;
              }
              Navigator.pop(
                dialogContext,
                Color(0xFF000000 | int.parse(value, radix: 16)),
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () {
                final value = input.text.trim().replaceFirst('#', '');
                if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(value)) {
                  setDialogState(() => error = l.actionFailed);
                  return;
                }
                Navigator.pop(
                  dialogContext,
                  Color(0xFF000000 | int.parse(value, radix: 16)),
                );
              },
              child: Text(l.editorApply),
            ),
          ],
        ),
      ),
    );
    input.dispose();
    if (selected != null && mounted) {
      _selectAndDismiss(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      top: false,
      child: Padding(
        key: const ValueKey('word-color-palette'),
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).pop(),
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                ),
              ],
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                const spacing = 12.0;
                final diameter = ((constraints.maxWidth - spacing * 5) / 6)
                    .clamp(38.0, 48.0);
                return Wrap(
                  spacing: spacing,
                  runSpacing: 12,
                  children: [
                    for (final color in widget.palette)
                      _colorCircle(
                        color: color,
                        diameter: diameter,
                        isSelected:
                            _selectedColor.toARGB32() == color.toARGB32(),
                        onTap: () => _selectAndDismiss(color),
                        scheme: scheme,
                      ),
                    if (widget.allowCustom) _customColorButton(diameter),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _colorCircle({
    required Color color,
    required double diameter,
    required bool isSelected,
    required VoidCallback onTap,
    required ColorScheme scheme,
  }) {
    final transparent = color == Colors.transparent;
    final isLight = transparent || color.computeLuminance() > .65;

    return Semantics(
      button: true,
      selected: isSelected,
      child: InkWell(
        key: ValueKey(
          'word-color-${color == Colors.transparent
              ? 'No color'
              : color == fontColorPalette[5]
              ? 'Red'
              : color.toARGB32() == 0xFF00FFFF
              ? 'Cyan'
              : editorColorHex(color)}',
        ),
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: diameter,
          height: diameter,
          decoration: BoxDecoration(
            color: transparent ? scheme.surfaceContainerHighest : color,
            shape: BoxShape.circle,
            border: Border.all(
              color: isLight ? scheme.outlineVariant : Colors.transparent,
              width: 1,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: (transparent ? Colors.black : color).withValues(
                        alpha: .35,
                      ),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: isSelected
                ? Icon(
                    Icons.check_rounded,
                    size: 22,
                    color: isLight ? Colors.black87 : Colors.white,
                  )
                : transparent
                ? Icon(
                    Icons.format_color_reset_rounded,
                    size: 20,
                    color: scheme.onSurfaceVariant,
                  )
                : null,
          ),
        ),
      ),
    );
  }

  Widget _customColorButton(double diameter) {
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: _pickCustomColor,
      child: Container(
        width: diameter,
        height: diameter,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: SweepGradient(
            colors: [
              Colors.red,
              Colors.yellow,
              Colors.green,
              Colors.cyan,
              Colors.blue,
              Colors.purple,
              Colors.red,
            ],
          ),
        ),
        child: const Center(
          child: Icon(Icons.colorize_rounded, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}

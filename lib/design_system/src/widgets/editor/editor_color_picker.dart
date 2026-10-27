import 'package:flutter/material.dart';
import '../../theme/app_motion.dart';
import '../app_dialog.dart';
import '../app_iconify.dart';

Future<Color?> showEditorColorPicker(
  BuildContext context, {
  required String title,
  required String cancelLabel,
  required String applyLabel,
  required String invalidLabel,
  Color? current,
  bool allowTransparent = false,
  List<Color>? palette,
}) => showModalBottomSheet<Color>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  backgroundColor: Theme.of(context).colorScheme.surface,
  barrierColor: Colors.black.withValues(alpha: .32),
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
  ),
  clipBehavior: Clip.antiAlias,
  sheetAnimationStyle: AppMotion.sheet(context),
  builder: (_) => _ColorPicker(
    title: title,
    cancelLabel: cancelLabel,
    applyLabel: applyLabel,
    invalidLabel: invalidLabel,
    current: current,
    allowTransparent: allowTransparent,
    palette: palette,
  ),
);

String editorColorHex(Color color) =>
    '#${(color.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}';

const _palette = <Color>[
  Color(0xffffffff),
  Color(0xffbdbdbd),
  Color(0xff858585),
  Color(0xff424242),
  Color(0xffffff00),
  Color(0xff00e600),
  Color(0xff00d9e8),
  Color(0xff1010ef),
  Color(0xfff20d17),
  Color(0xff990000),
  Color(0xff898900),
  Color(0xff078c17),
  Color(0xffec00d9),
  Color(0xff17137f),
  Color(0xff850080),
  Color(0xff000000),
  Color(0xffa52a2a),
];

class _ColorPicker extends StatefulWidget {
  const _ColorPicker({
    required this.title,
    required this.cancelLabel,
    required this.applyLabel,
    required this.invalidLabel,
    this.current,
    this.allowTransparent = false,
    this.palette,
  });
  final String title, cancelLabel, applyLabel, invalidLabel;
  final Color? current;
  final bool allowTransparent;
  final List<Color>? palette;

  @override
  State<_ColorPicker> createState() => _ColorPickerState();
}

class _ColorPickerState extends State<_ColorPicker> {
  Future<void> _customColor() async {
    final selected = await showDialog<Color>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (_) => _EditorHexColorDialog(
        title: widget.title,
        cancelLabel: widget.cancelLabel,
        applyLabel: widget.applyLabel,
        invalidLabel: widget.invalidLabel,
        initialValue: editorColorHex(widget.current ?? Colors.black),
      ),
    );
    if (selected != null && mounted) Navigator.pop(context, selected);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 6, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 28),
              child: Text(
                widget.title,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            LayoutBuilder(
              builder: (context, constraints) {
                const spacing = 14.0;
                final diameter = ((constraints.maxWidth - spacing * 5) / 6)
                    .clamp(42.0, 58.0);
                return Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: spacing,
                  runSpacing: 20,
                  children: [
                    if (widget.allowTransparent)
                      _swatch(Colors.transparent, diameter, colors),
                    for (final color in (widget.palette ?? _palette))
                      _swatch(color, diameter, colors),
                    if (widget.palette == null)
                      Semantics(
                        label: widget.title,
                        button: true,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: _customColor,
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
                            child: const Icon(
                              Icons.colorize_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _swatch(Color color, double diameter, ColorScheme colors) {
    final selected = widget.current?.toARGB32() == color.toARGB32();
    final transparent = color == Colors.transparent;
    return Semantics(
      label: transparent ? 'No color' : editorColorHex(color),
      button: true,
      selected: selected,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => Navigator.pop(context, color),
        child: Container(
          width: diameter,
          height: diameter,
          decoration: BoxDecoration(
            color: transparent ? colors.surfaceContainerHighest : color,
            shape: BoxShape.circle,
            border: Border.all(
              color: color == Colors.white || transparent
                  ? colors.outlineVariant
                  : color,
              width: color == Colors.white || transparent ? 1 : 0,
            ),
          ),
          child: selected
              ? AppIconifyMaterial(
                  Icons.check_rounded,
                  color: transparent || color.computeLuminance() > .5
                      ? Colors.black
                      : Colors.white,
                )
              : transparent
              ? Icon(
                  Icons.format_color_reset_rounded,
                  color: colors.onSurfaceVariant,
                )
              : null,
        ),
      ),
    );
  }
}

class _EditorHexColorDialog extends StatefulWidget {
  const _EditorHexColorDialog({
    required this.title,
    required this.cancelLabel,
    required this.applyLabel,
    required this.invalidLabel,
    required this.initialValue,
  });

  final String title, cancelLabel, applyLabel, invalidLabel, initialValue;

  @override
  State<_EditorHexColorDialog> createState() => _EditorHexColorDialogState();
}

class _EditorHexColorDialogState extends State<_EditorHexColorDialog> {
  late final _input = TextEditingController(text: widget.initialValue);
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _input.text.trim().replaceFirst('#', '');
    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(value)) {
      setState(() => _error = widget.invalidLabel);
      return;
    }
    setState(() => _error = null);
    Navigator.pop(context, Color(0xff000000 | int.parse(value, radix: 16)));
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _input,
      autofocus: true,
      decoration: InputDecoration(labelText: '#RRGGBB', errorText: _error),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(widget.cancelLabel),
      ),
      FilledButton(onPressed: _submit, child: Text(widget.applyLabel)),
    ],
  );
}

import '../app_iconify.dart';
import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_motion.dart';

Future<Color?> showEditorColorPicker(
  BuildContext context, {
  required String title,
  required String cancelLabel,
  required String applyLabel,
  required String invalidLabel,
  Color? current,
}) => showDialog<Color>(
  context: context,
  animationStyle: AppMotion.dialog(context),
  builder: (_) => _ColorPicker(
    title: title,
    cancelLabel: cancelLabel,
    applyLabel: applyLabel,
    invalidLabel: invalidLabel,
    current: current,
  ),
);

String editorColorHex(Color color) =>
    '#${(color.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}';

class _ColorPicker extends StatefulWidget {
  const _ColorPicker({
    required this.title,
    required this.cancelLabel,
    required this.applyLabel,
    required this.invalidLabel,
    this.current,
  });
  final String title, cancelLabel, applyLabel, invalidLabel;
  final Color? current;
  @override
  State<_ColorPicker> createState() => _ColorPickerState();
}

class _ColorPickerState extends State<_ColorPicker> {
  late final _input = TextEditingController(
    text: editorColorHex(widget.current ?? Colors.black),
  );
  String? _error;
  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _apply() {
    final value = _input.text.trim().replaceFirst('#', '');
    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(value)) {
      setState(() => _error = widget.invalidLabel);
      return;
    }
    Navigator.pop(context, Color(0xff000000 | int.parse(value, radix: 16)));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SingleChildScrollView(
      child: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _input,
              decoration: InputDecoration(
                labelText: '#RRGGBB',
                errorText: _error,
              ),
              onSubmitted: (_) => _apply(),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final color in const [
                  Colors.black,
                  Colors.white,
                  Colors.red,
                  Colors.orange,
                  Colors.yellow,
                  Colors.green,
                  Colors.teal,
                  Colors.blue,
                  Colors.indigo,
                  Colors.purple,
                  Colors.pink,
                  Colors.grey,
                ])
                  Semantics(
                    label: editorColorHex(color),
                    button: true,
                    selected: widget.current == color,
                    child: Tooltip(
                      message: editorColorHex(color),
                      child: InkWell(
                        borderRadius: AppRadius.badge,
                        onTap: () => Navigator.pop(context, color),
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: AppRadius.badge,
                            border: Border.all(
                              color: Theme.of(context).colorScheme.outline,
                            ),
                          ),
                          child: widget.current == color
                              ? AppIconifyMaterial(
                                  Icons.check_rounded,
                                  color: color.computeLuminance() > .5
                                      ? Colors.black
                                      : Colors.white,
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(widget.cancelLabel),
      ),
      FilledButton(onPressed: _apply, child: Text(widget.applyLabel)),
    ],
  );
}

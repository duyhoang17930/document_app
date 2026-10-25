import 'package:flutter/material.dart';

import '../app_dialog.dart';
import '../../theme/app_motion.dart';

Future<double?> showEditorNumberDialog(
  BuildContext context, {
  required String title,
  required double initialValue,
  required double min,
  required double max,
  required String errorLabel,
  required String cancelLabel,
  required String applyLabel,
}) => showDialog<double>(
  context: context,
  animationStyle: AppMotion.dialog(context),
  builder: (_) => _NumberDialog(
    title: title,
    initialValue: initialValue,
    min: min,
    max: max,
    errorLabel: errorLabel,
    cancelLabel: cancelLabel,
    applyLabel: applyLabel,
  ),
);

class _NumberDialog extends StatefulWidget {
  const _NumberDialog({
    required this.title,
    required this.initialValue,
    required this.min,
    required this.max,
    required this.errorLabel,
    required this.cancelLabel,
    required this.applyLabel,
  });
  final String title, errorLabel, cancelLabel, applyLabel;
  final double initialValue, min, max;
  @override
  State<_NumberDialog> createState() => _NumberDialogState();
}

class _NumberDialogState extends State<_NumberDialog> {
  late final _controller = TextEditingController(
    text: widget.initialValue.toString(),
  );
  bool _invalid = false;
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _apply() {
    final value = double.tryParse(_controller.text.trim());
    if (value == null ||
        !value.isFinite ||
        value < widget.min ||
        value > widget.max) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    title: Text(widget.title),
    scrollable: true,
    content: TextField(
      controller: _controller,
      autofocus: true,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        errorText: _invalid ? widget.errorLabel : null,
      ),
      onSubmitted: (_) => _apply(),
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

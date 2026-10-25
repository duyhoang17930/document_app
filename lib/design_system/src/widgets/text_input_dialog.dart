import 'package:flutter/material.dart';

import 'app_dialog.dart';
import '../theme/app_motion.dart';

class TextInputDialog extends StatefulWidget {
  const TextInputDialog({
    super.key,
    required this.title,
    this.initialText = '',
    this.hintText,
    this.confirmLabel = 'Save',
    this.cancelLabel = 'Cancel',
    this.obscureText = false,
    this.autofocus = true,
    this.maxLines = 1,
    this.validator,
  });

  final String title;
  final String initialText;
  final String? hintText;
  final String confirmLabel;
  final String cancelLabel;
  final bool obscureText;
  final bool autofocus;
  final int? maxLines;
  final String? Function(String)? validator;

  static Future<String?> show(
    BuildContext context, {
    required String title,
    String initialText = '',
    String? hintText,
    String? confirmLabel,
    String? cancelLabel,
    bool obscureText = false,
    bool autofocus = true,
    int? maxLines = 1,
    bool barrierDismissible = true,
    String? Function(String)? validator,
  }) {
    return showDialog<String>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      barrierDismissible: barrierDismissible,
      builder: (context) => TextInputDialog(
        title: title,
        validator: validator,
        initialText: initialText,
        hintText: hintText,
        confirmLabel: confirmLabel ?? 'Save',
        cancelLabel: cancelLabel ?? 'Cancel',
        obscureText: obscureText,
        autofocus: autofocus,
        maxLines: obscureText ? 1 : maxLines,
      ),
    );
  }

  @override
  State<TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<TextInputDialog> {
  late final TextEditingController _controller;
  String? _error;

  void _submit() {
    final value = widget.obscureText
        ? _controller.text
        : _controller.text.trim();
    final error = widget.validator?.call(value);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context, value);
  }

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: Text(widget.title),
      scrollable: true,
      content: TextField(
        controller: _controller,
        autofocus: widget.autofocus,
        obscureText: widget.obscureText,
        maxLines: widget.obscureText ? 1 : widget.maxLines,
        decoration: InputDecoration(
          hintText: widget.hintText,
          errorText: _error,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(widget.cancelLabel),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.confirmLabel)),
      ],
    );
  }
}

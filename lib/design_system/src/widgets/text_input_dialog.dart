import 'package:flutter/material.dart';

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
  });

  final String title;
  final String initialText;
  final String? hintText;
  final String confirmLabel;
  final String cancelLabel;
  final bool obscureText;
  final bool autofocus;
  final int? maxLines;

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
  }) {
    return showDialog<String>(
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (context) => TextInputDialog(
        title: title,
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
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: widget.autofocus,
        obscureText: widget.obscureText,
        maxLines: widget.obscureText ? 1 : widget.maxLines,
        decoration: widget.hintText != null
            ? InputDecoration(hintText: widget.hintText)
            : null,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(widget.cancelLabel),
        ),
        FilledButton(
          onPressed: () {
            final text = widget.obscureText
                ? _controller.text
                : _controller.text.trim();
            Navigator.pop(context, text);
          },
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}


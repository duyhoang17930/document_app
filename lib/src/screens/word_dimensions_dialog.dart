import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart';

import '../l10n/word_localizations.dart';
import 'word_popup_theme.dart';

class WordDimensionsDialog extends StatefulWidget {
  const WordDimensionsDialog({
    required this.image,
    required this.first,
    required this.second,
    super.key,
  });
  final bool image;
  final double first;
  final double second;

  static Future<(double, double)?> show(
    BuildContext context, {
    bool image = false,
    double first = 2,
    double second = 2,
  }) => showDialog<(double, double)>(
    context: context,
    animationStyle: AppMotion.dialog(context),
    builder: (context) => wordPopupContent(
      context,
      (_) => WordDimensionsDialog(image: image, first: first, second: second),
    ),
  );

  @override
  State<WordDimensionsDialog> createState() => _WordDimensionsDialogState();
}

class _WordDimensionsDialogState extends State<WordDimensionsDialog> {
  final _form = GlobalKey<FormState>();
  late final _first = TextEditingController(
    text: widget.first.round().toString(),
  );
  late final _second = TextEditingController(
    text: widget.second.round().toString(),
  );

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = WordLocalizations.of(context);
    String? validate(String? value, int maximum) {
      final number = int.tryParse(value ?? '');
      return number == null || number < 1 || number > maximum
          ? l.wordMedia('invalidDimensions')
          : null;
    }

    return AlertDialog(
      title: Text(l.wordMedia(widget.image ? 'resizeImage' : 'insertTable')),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _first,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: l.wordMedia(widget.image ? 'width' : 'rows'),
              ),
              validator: (value) => validate(value, widget.image ? 2000 : 20),
              onChanged: (value) {
                if (widget.image && int.tryParse(value) != null) {
                  _second.text =
                      (int.parse(value) * widget.second / widget.first)
                          .round()
                          .toString();
                }
              },
            ),
            TextFormField(
              controller: _second,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: l.wordMedia(widget.image ? 'height' : 'columns'),
              ),
              validator: (value) => validate(value, widget.image ? 2000 : 10),
              onChanged: (value) {
                if (widget.image && int.tryParse(value) != null) {
                  _first.text =
                      (int.parse(value) * widget.first / widget.second)
                          .round()
                          .toString();
                }
              },
            ),
            if (widget.image)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(l.wordMedia('keepRatio')),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.wordMedia('cancel')),
        ),
        FilledButton(
          onPressed: () {
            if (_form.currentState!.validate()) {
              Navigator.pop(context, (
                double.parse(_first.text),
                double.parse(_second.text),
              ));
            }
          },
          child: Text(l.wordMedia('apply')),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';

Future<Color?> showDocumentColorPicker(
  BuildContext context,
) => showDialog<Color>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text(AppLocalizations.of(context).editorColor),
    content: SizedBox(
      width: 280,
      child: Wrap(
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
              label:
                  '#${(color.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}',
              button: true,
              child: InkWell(
                onTap: () => Navigator.pop(context, color),
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(AppLocalizations.of(context).cancel),
      ),
    ],
  ),
);

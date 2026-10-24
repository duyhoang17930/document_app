import 'package:document_app/design_system/design_system.dart';
import 'package:flutter/material.dart';

Future<bool?> chooseSpreadsheetPdfLayout(
  BuildContext context,
) => showDialog<bool>(
  context: context,
  animationStyle: AppMotion.dialog(context),
  builder: (context) => AlertDialog(
    title: const Text('Spreadsheet PDF'),
    content: const Text(
      'Keep sheet layout preserves cell positions, sizes and merged areas. All cell text expands long values into readable continuation rows.',
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('All cell text'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, true),
        child: const Text('Keep sheet layout'),
      ),
    ],
  ),
);

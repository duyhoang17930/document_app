import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart';

Future<String?> promptSpreadsheetFormula(
  BuildContext context,
  String function,
) async {
  final labels = switch (function) {
    'TODAY' || 'NOW' => <String>[],
    'IF' => ['Condition', 'Value if true', 'Value if false'],
    'IFERROR' => ['Value', 'Value if error'],
    'DATE' => ['Year', 'Month', 'Day'],
    'ROUND' => ['Number', 'Decimal places'],
    'MOD' => ['Number', 'Divisor'],
    'POWER' => ['Number', 'Exponent'],
    'LEFT' || 'RIGHT' => ['Text or cell', 'Character count'],
    'MID' => ['Text or cell', 'Start position', 'Character count'],
    'VLOOKUP' || 'HLOOKUP' => [
      'Lookup value',
      'Table range',
      'Result index',
      'Approximate match (TRUE/FALSE)',
    ],
    'XLOOKUP' => [
      'Lookup value',
      'Lookup range',
      'Result range',
      'If not found',
    ],
    'INDEX' => ['Range', 'Row index', 'Column index'],
    'MATCH' => ['Lookup value', 'Range', 'Match type (-1, 0, 1)'],
    'SUMIF' => ['Criteria range', 'Criteria', 'Sum range'],
    'SUMIFS' => ['Sum range', 'Criteria range', 'Criteria'],
    'COUNTIF' || 'COUNTIFS' => ['Criteria range', 'Criteria'],
    _ => ['Arguments (cells, ranges or expressions, separated by commas)'],
  };
  final controllers = [for (final _ in labels) TextEditingController()];
  final formKey = GlobalKey<FormState>();
  final route = DialogRoute<String>(
    context: context,
    animationStyle: AppMotion.dialog(context),
    builder: (context) => AlertDialog(
      title: Text('$function arguments'),
      content: Form(
        key: formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Use cell references such as A1 or A1:A10. Put literal text in double quotes.',
              ),
              for (var i = 0; i < labels.length; i++)
                TextFormField(
                  controller: controllers[i],
                  decoration: InputDecoration(labelText: labels[i]),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Enter an argument'
                      : null,
                ),
              if (labels.isEmpty) Text('=$function()'),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (formKey.currentState!.validate()) {
              Navigator.pop(
                context,
                '=$function(${controllers.map((c) => c.text.trim()).join(',')})',
              );
            }
          },
          child: const Text('Insert'),
        ),
      ],
    ),
  );
  final result = await Navigator.of(context).push(route);
  await route.completed;
  for (final c in controllers) {
    c.dispose();
  }
  return result;
}

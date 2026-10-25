part of 'xlsx_engine.dart';

Color? _colorFromExcel(String? value) {
  if (value == null || value.isEmpty) return null;
  final normalized = value.replaceFirst('#', '');
  final hex = normalized.length == 6 ? 'FF$normalized' : normalized;
  final parsed = int.tryParse(hex, radix: 16);
  return parsed == null ? null : Color(parsed);
}

String _columnName(int number) {
  var value = number + 1;
  final output = StringBuffer();
  while (value > 0) {
    final remainder = (value - 1) % 26;
    output.writeCharCode(65 + remainder);
    value = (value - 1) ~/ 26;
  }
  return output.toString().split('').reversed.join();
}

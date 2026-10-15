import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('evaluates criteria, lookup, text, date, and math functions', () {
    final cells = <String, Object>{
      'A1': 1,
      'A2': 2,
      'A3': 3,
      'B1': 'North',
      'B2': 'South',
      'B3': 'North',
      'C1': 10,
      'C2': 20,
      'C3': 30,
      'E1': 1,
      'F1': 'One',
      'E2': 2,
      'F2': 'Two',
    };
    final engine = const SpreadsheetFormulaEngine();
    Object evaluate(String formula) => engine.evaluate(
      formula,
      readCell: (address) => cells[address.replaceAll(r'$', '')] ?? '',
      readRange: (start, end) => _range(cells, start, end),
    );

    expect(evaluate('=SUMIF(B1:B3,"North",C1:C3)'), 40);
    expect(evaluate('=SUMIFS(C1:C3,A1:A3,">1",B1:B3,"North")'), 30);
    expect(evaluate('=COUNTIF(B1:B3,"North")'), 2);
    expect(evaluate('=COUNTIFS(A1:A3,">1",B1:B3,"North")'), 1);
    expect(evaluate('=VLOOKUP(2,E1:F2,2,FALSE)'), 'Two');
    expect(evaluate('=HLOOKUP("One",E1:F2,2,FALSE)'), 'Two');
    expect(evaluate('=XLOOKUP("Two",F1:F2,E1:E2,"missing")'), 2);
    expect(evaluate('=INDEX(E1:F2,2,2)'), 'Two');
    expect(evaluate('=MATCH("Two",F1:F2,0)'), 2);
    expect(evaluate('=IFERROR(1/0,"safe")'), 'safe');
    expect(evaluate('=LEFT("abcdef",2)'), 'ab');
    expect(evaluate('=RIGHT("abcdef",2)'), 'ef');
    expect(evaluate('=MID("abcdef",2,3)'), 'bcd');
    expect(evaluate('=LEN(TRIM("  a  b  "))'), 3);
    expect(evaluate('=ABS(-4)+MOD(7,3)+POWER(2,3)'), 13);
    expect(evaluate(r'=A1+$A$2+$A3+A$3'), 9);
    expect(evaluate('=TODAY()'), isA<double>());
    expect(evaluate('=NOW()'), isA<double>());
  });

  test('tracks references and translates mixed references', () {
    const engine = SpreadsheetFormulaEngine();
    expect(
      engine.references(r"=SUM('Sales Data'!$A$1:B2,Sheet2!C3)"),
      containsAll(<String>["'Sales Data'!\$A\$1:B2", 'Sheet2!C3']),
    );
    expect(
      engine.translateReferences(
        r'=A1+$B$2+C$3+$D4',
        rowDelta: 2,
        columnDelta: 1,
      ),
      r'=B3+$B$2+D$3+$D6',
    );
  });
}

List<Object> _range(Map<String, Object> cells, String start, String end) {
  final startMatch = RegExp(r'([A-Z]+)([0-9]+)$').firstMatch(start);
  final endMatch = RegExp(r'([A-Z]+)([0-9]+)$').firstMatch(end);
  final startColumn = _columnNumber(startMatch!.group(1)!);
  final endColumn = _columnNumber(endMatch!.group(1)!);
  final startRow = int.parse(startMatch.group(2)!);
  final endRow = int.parse(endMatch.group(2)!);
  return [
    for (var row = startRow; row <= endRow; row++)
      for (var column = startColumn; column <= endColumn; column++)
        cells['${_columnName(column)}$row'] ?? '',
  ];
}

int _columnNumber(String value) {
  var result = 0;
  for (final code in value.codeUnits) {
    result = result * 26 + code - 64;
  }
  return result - 1;
}

String _columnName(int number) {
  var value = number + 1;
  final result = StringBuffer();
  while (value > 0) {
    final remainder = (value - 1) % 26;
    result.writeCharCode(65 + remainder);
    value = (value - 1) ~/ 26;
  }
  return result.toString().split('').reversed.join();
}

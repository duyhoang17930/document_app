import 'dart:math' as math;

/// Offline Excel-compatible formula evaluation for the spreadsheet model.
///
/// Unsupported or invalid expressions return Excel-style errors instead of
/// silently producing a plausible value.
final class SpreadsheetFormulaEngine {
  const SpreadsheetFormulaEngine();

  Object evaluate(
    String formula, {
    required Object Function(String address) readCell,
    required List<Object> Function(String start, String end) readRange,
  }) {
    final source = formula.startsWith('=') ? formula.substring(1) : formula;
    if (source.trim().isEmpty) return '#VALUE!';
    try {
      return _Parser(source, readCell: readCell, readRange: readRange).parse();
    } on SpreadsheetFormulaError catch (error) {
      return error.code;
    } on _FormulaError catch (error) {
      return error.code;
    } on Object {
      return '#VALUE!';
    }
  }

  List<String> references(String formula) {
    final tokens = _Tokenizer(
      formula.startsWith('=') ? formula.substring(1) : formula,
    ).tokenize();
    final result = <String>[];
    for (var i = 0; i < tokens.length; i++) {
      if (tokens[i].kind != _TokenKind.identifier ||
          !_isCellReference(tokens[i].text)) {
        continue;
      }
      if (i + 2 < tokens.length &&
          tokens[i + 1].text == ':' &&
          _isCellReference(tokens[i + 2].text)) {
        result.add('${tokens[i].text}:${tokens[i + 2].text}');
        i += 2;
      } else {
        result.add(tokens[i].text);
      }
    }
    return result;
  }

  String renameSheetReferences(String formula, String oldName, String newName) {
    final pattern = RegExp(
      r"(?:'[^']*(?:''[^']*)*'|[A-Za-z_][A-Za-z0-9_. ]*)!",
    );
    return formula.replaceAllMapped(pattern, (match) {
      var quoted = false;
      for (var i = 0; i < match.start; i++) {
        if (formula[i] == '"') quoted = !quoted;
      }
      if (quoted) return match.group(0)!;
      final name = match.group(0)!;
      if (_unquoteSheet(name.substring(0, name.length - 1)).toLowerCase() !=
          oldName.toLowerCase()) {
        return name;
      }
      return "'${newName.replaceAll("'", "''")}'!";
    });
  }

  String translateReferences(
    String formula, {
    int rowDelta = 0,
    int columnDelta = 0,
    bool Function(String? sheetName)? shouldShift,
    int? rowAt,
    int? columnAt,
  }) {
    const sheetPattern = r"(?:'[^']*(?:''[^']*)*'|[A-Za-z_][A-Za-z0-9_. ]*)!";
    const cellPattern = r'\$?[A-Za-z]{1,3}\$?[0-9]+';
    final pattern = RegExp(
      '(?<![A-Za-z0-9_.])(?:$sheetPattern)?$cellPattern(?::(?:$sheetPattern)?$cellPattern)?(?![A-Za-z0-9_(])',
    );
    final coordinate = RegExp(r'^(\$?)([A-Za-z]{1,3})(\$?)([0-9]+)$');
    return formula.replaceAllMapped(pattern, (match) {
      final full = match.group(0)!;
      var quoted = false;
      for (var i = 0; i < match.start; i++) {
        if (formula[i] == '"') quoted = !quoted;
      }
      if (quoted) return full;
      final endpoints = full.split(':');
      String prefixOf(String value) => value.contains('!')
          ? value.substring(0, value.lastIndexOf('!') + 1)
          : '';
      final firstPrefix = prefixOf(endpoints.first);
      final prefix = firstPrefix;
      final sheet = prefix.isEmpty
          ? null
          : _unquoteSheet(prefix.substring(0, prefix.length - 1));
      if (shouldShift != null && !shouldShift(sheet)) return full;
      final parts = endpoints
          .map(
            (value) =>
                coordinate.firstMatch(value.substring(prefixOf(value).length))!,
          )
          .toList();
      final columns = parts.map((p) => _columnNumber(p.group(2)!)).toList();
      final rows = parts.map((p) => int.parse(p.group(4)!)).toList();
      List<int>? shift(
        List<int> values,
        int delta,
        int? at,
        int absoluteGroup,
      ) {
        if (at == null) {
          return [
            for (var i = 0; i < values.length; i++)
              values[i] + (parts[i].group(absoluteGroup) == r'$' ? 0 : delta),
          ];
        }
        if (delta >= 0) {
          return [
            for (final value in values) value + (value >= at ? delta : 0),
          ];
        }
        final removedEnd = at - delta - 1;
        if (values.length == 1) {
          final value = values.single;
          if (value >= at && value <= removedEnd) return null;
          return [value > removedEnd ? value + delta : value];
        }
        final low = math.min(values.first, values.last);
        final high = math.max(values.first, values.last);
        if (low >= at && high <= removedEnd) return null;
        final newLow = low < at
            ? low
            : low <= removedEnd
            ? at
            : low + delta;
        final newHigh = high < at
            ? high
            : high <= removedEnd
            ? at - 1
            : high + delta;
        return values.first <= values.last
            ? [newLow, newHigh]
            : [newHigh, newLow];
      }

      final shiftedColumns = shift(columns, columnDelta, columnAt, 1);
      final shiftedRows = shift(rows, rowDelta, rowAt, 3);
      if (shiftedColumns == null ||
          shiftedRows == null ||
          shiftedColumns.any((v) => v < 0) ||
          shiftedRows.any((v) => v < 1)) {
        return '#REF!';
      }
      return [
        for (var i = 0; i < parts.length; i++)
          '${prefixOf(endpoints[i])}${parts[i].group(1)}${_columnName(shiftedColumns[i])}${parts[i].group(3)}${shiftedRows[i]}',
      ].join(':');
    });
  }
}

final class SpreadsheetFormulaError implements Exception {
  const SpreadsheetFormulaError(this.code);

  final String code;
}

final class _Parser {
  _Parser(String source, {required this.readCell, required this.readRange})
    : tokens = _Tokenizer(source).tokenize();

  final List<_Token> tokens;
  final Object Function(String address) readCell;
  final List<Object> Function(String start, String end) readRange;
  var index = 0;

  Object parse() {
    final value = comparison();
    if (!match(_TokenKind.end)) throw const _FormulaError('#VALUE!');
    return value;
  }

  Object comparison() {
    var left = concat();
    while (peek.kind == _TokenKind.operator &&
        const {'=', '<>', '<', '>', '<=', '>='}.contains(peek.text)) {
      final operator = advance().text;
      final right = concat();
      final compared = _compare(left, right);
      left = switch (operator) {
        '=' => compared == 0,
        '<>' => compared != 0,
        '<' => compared < 0,
        '>' => compared > 0,
        '<=' => compared <= 0,
        '>=' => compared >= 0,
        _ => false,
      };
    }
    return left;
  }

  Object concat() {
    var left = additive();
    while (matchOperator('&')) {
      left = _display(left) + _display(additive());
    }
    return left;
  }

  Object additive() {
    var left = multiplicative();
    while (peek.kind == _TokenKind.operator &&
        const {'+', '-'}.contains(peek.text)) {
      final operator = advance().text;
      final right = multiplicative();
      final a = _number(left);
      final b = _number(right);
      left = operator == '+' ? a + b : a - b;
    }
    return left;
  }

  Object multiplicative() {
    var left = unary();
    while (peek.kind == _TokenKind.operator &&
        const {'*', '/'}.contains(peek.text)) {
      final operator = advance().text;
      final right = unary();
      final a = _number(left);
      final b = _number(right);
      if (operator == '/' && b == 0) {
        throw const _FormulaError('#DIV/0!');
      }
      left = operator == '*' ? a * b : a / b;
    }
    return left;
  }

  Object unary() {
    if (matchOperator('+')) return _number(unary());
    if (matchOperator('-')) return -_number(unary());
    final left = primary();
    if (matchOperator('^')) {
      return math.pow(_number(left), _number(unary())).toDouble();
    }
    return left;
  }

  Object primary() {
    final token = advance();
    switch (token.kind) {
      case _TokenKind.number:
        return double.parse(token.text);
      case _TokenKind.string:
        return token.text;
      case _TokenKind.identifier:
        if (match(_TokenKind.leftParen)) return function(token.text);
        final upper = token.text.toUpperCase();
        if (upper == 'TRUE') return true;
        if (upper == 'FALSE') return false;
        if (upper.startsWith('#')) throw _FormulaError(upper);
        if (!_isCellReference(token.text)) {
          throw const _FormulaError('#NAME?');
        }
        if (matchOperator(':')) {
          final end = advance();
          if (end.kind != _TokenKind.identifier ||
              !_isCellReference(end.text)) {
            throw const _FormulaError('#REF!');
          }
          return range(token.text, end.text);
        }
        return readCell(token.text);
      case _TokenKind.leftParen:
        final value = comparison();
        expect(_TokenKind.rightParen);
        return value;
      case _TokenKind.end:
      case _TokenKind.operator:
      case _TokenKind.comma:
      case _TokenKind.rightParen:
        throw const _FormulaError('#VALUE!');
    }
  }

  _Range range(String start, String end) =>
      _Range(readRange(start, end), start: start, end: end);

  Object function(String name) {
    final args = <_Arg>[];
    if (!match(_TokenKind.rightParen)) {
      do {
        try {
          args.add(_Arg.value(comparison()));
        } on _FormulaError catch (error) {
          args.add(_Arg.error(error.code));
        }
      } while (match(_TokenKind.comma));
      expect(_TokenKind.rightParen);
    }
    final upper = name.toUpperCase();
    if (upper == 'IFERROR') {
      if (args.length != 2) throw const _FormulaError('#VALUE!');
      return args[0].error == null ? value(args[0]) : value(args[1]);
    }
    for (final arg in args) {
      if (arg.error != null) throw _FormulaError(arg.error!);
    }
    switch (upper) {
      case 'SUM':
        return flatten(args).fold<double>(0, (a, b) => a + _number(b));
      case 'AVERAGE':
        final values = flatten(args);
        if (values.isEmpty) throw const _FormulaError('#DIV/0!');
        return values.fold<double>(0, (a, b) => a + _number(b)) / values.length;
      case 'COUNT':
        return flatten(args).where(_isNumeric).length.toDouble();
      case 'COUNTA':
        return flatten(
          args,
        ).where((value) => _display(value).isNotEmpty).length.toDouble();
      case 'MIN':
        return _numericAggregate(args, (a, b) => a < b ? a : b);
      case 'MAX':
        return _numericAggregate(args, (a, b) => a > b ? a : b);
      case 'PRODUCT':
        return flatten(args).fold<double>(1, (a, b) => a * _number(b));
      case 'IF':
        if (args.length < 2 || args.length > 3) {
          throw const _FormulaError('#VALUE!');
        }
        return _truthy(value(args[0]))
            ? value(args[1])
            : (args.length == 3 ? value(args[2]) : false);
      case 'AND':
        return flatten(args).every(_truthy);
      case 'OR':
        return flatten(args).any(_truthy);
      case 'NOT':
        return !_truthy(value(args[0]));
      case 'ROUND':
        final places = args.length > 1 ? _int(value(args[1])) : 0;
        final factor = math.pow(10, places).toDouble();
        return (_number(value(args[0])) * factor).round() / factor;
      case 'ABS':
        return _number(value(args[0])).abs();
      case 'MOD':
        final divisor = _number(value(args[1]));
        if (divisor == 0) throw const _FormulaError('#DIV/0!');
        return _number(value(args[0])) % divisor;
      case 'POWER':
        return math
            .pow(_number(value(args[0])), _number(value(args[1])))
            .toDouble();
      case 'SQRT':
        final number = _number(value(args[0]));
        if (number < 0) throw const _FormulaError('#NUM!');
        return math.sqrt(number);
      case 'CONCAT':
      case 'CONCATENATE':
        return args.map((arg) => _display(value(arg))).join();
      case 'LEFT':
        final text = _display(value(args[0]));
        final count = args.length > 1 ? _int(value(args[1])) : 1;
        return text.substring(0, count.clamp(0, text.length));
      case 'RIGHT':
        final text = _display(value(args[0]));
        final count = args.length > 1 ? _int(value(args[1])) : 1;
        return text.substring((text.length - count).clamp(0, text.length));
      case 'MID':
        final text = _display(value(args[0]));
        final start = _int(value(args[1])) - 1;
        final count = _int(value(args[2]));
        if (start < 0 || count < 0) throw const _FormulaError('#VALUE!');
        if (start >= text.length) return '';
        return text.substring(start, (start + count).clamp(0, text.length));
      case 'LEN':
        return _display(value(args[0])).length.toDouble();
      case 'TRIM':
        return _display(value(args[0])).trim().replaceAll(RegExp(r'\s+'), ' ');
      case 'UPPER':
        return _display(value(args[0])).toUpperCase();
      case 'LOWER':
        return _display(value(args[0])).toLowerCase();
      case 'SUMIF':
        return _sumIf(args);
      case 'SUMIFS':
        return _sumIfs(args);
      case 'COUNTIF':
        return _countIf(args);
      case 'COUNTIFS':
        return _countIfs(args);
      case 'AVERAGEIF':
        return _averageIf(args);
      case 'VLOOKUP':
        return _vlookup(args);
      case 'HLOOKUP':
        return _hlookup(args);
      case 'XLOOKUP':
        return _xlookup(args);
      case 'INDEX':
        return _index(args);
      case 'MATCH':
        return _match(args);
      case 'ISBLANK':
        return _display(value(args[0])).isEmpty;
      case 'ISNUMBER':
        return _isNumeric(value(args[0]));
      case 'ISTEXT':
        return value(args[0]) is String && !_isError(value(args[0]));
      case 'DATE':
        return _dateSerial(
          _int(value(args[0])),
          _int(value(args[1])),
          _int(value(args[2])),
        );
      case 'TODAY':
        final today = DateTime.now();
        return _dateSerial(today.year, today.month, today.day);
      case 'NOW':
        final now = DateTime.now();
        return _dateSerial(now.year, now.month, now.day) +
            (now.hour * 3600 + now.minute * 60 + now.second) / 86400;
      default:
        throw const _FormulaError('#NAME?');
    }
  }

  Object _sumIf(List<_Arg> args) {
    final criteriaRange = rangeArg(args, 0);
    final criteria = value(args[1]);
    final sumRange = args.length > 2 ? rangeArg(args, 2) : criteriaRange;
    var total = 0.0;
    for (var i = 0; i < criteriaRange.values.length; i++) {
      if (i < sumRange.values.length &&
          _matches(criteriaRange.values[i], criteria)) {
        total += _number(sumRange.values[i]);
      }
    }
    return total;
  }

  Object _sumIfs(List<_Arg> args) {
    if (args.length < 3 || args.length.isEven) {
      throw const _FormulaError('#VALUE!');
    }
    final sumRange = rangeArg(args, 0);
    final ranges = <_Range>[];
    final criteria = <Object>[];
    for (var i = 1; i < args.length; i += 2) {
      ranges.add(rangeArg(args, i));
      criteria.add(value(args[i + 1]));
    }
    var total = 0.0;
    for (var index = 0; index < sumRange.values.length; index++) {
      var matches = true;
      for (var i = 0; i < ranges.length; i++) {
        if (index >= ranges[i].values.length ||
            !_matches(ranges[i].values[index], criteria[i])) {
          matches = false;
          break;
        }
      }
      if (matches) total += _number(sumRange.values[index]);
    }
    return total;
  }

  Object _countIf(List<_Arg> args) {
    final range = rangeArg(args, 0);
    final criteria = value(args[1]);
    return range.values
        .where((item) => _matches(item, criteria))
        .length
        .toDouble();
  }

  Object _countIfs(List<_Arg> args) {
    if (args.length < 2 || args.length.isOdd) {
      throw const _FormulaError('#VALUE!');
    }
    final ranges = <_Range>[];
    final criteria = <Object>[];
    for (var i = 0; i < args.length; i += 2) {
      ranges.add(rangeArg(args, i));
      criteria.add(value(args[i + 1]));
    }
    var count = 0;
    for (var index = 0; index < ranges.first.values.length; index++) {
      if (ranges.every(
        (range) =>
            index < range.values.length &&
            _matches(range.values[index], criteria[ranges.indexOf(range)]),
      )) {
        count++;
      }
    }
    return count.toDouble();
  }

  Object _averageIf(List<_Arg> args) {
    final range = rangeArg(args, 0);
    final criteria = value(args[1]);
    final numbers = [
      for (final item in range.values)
        if (_matches(item, criteria)) _number(item),
    ];
    if (numbers.isEmpty) throw const _FormulaError('#DIV/0!');
    return numbers.reduce((a, b) => a + b) / numbers.length;
  }

  Object _vlookup(List<_Arg> args) {
    final table = rangeArg(args, 1);
    final lookup = value(args[0]);
    final column = _int(value(args[2])) - 1;
    final approximate = args.length < 4 || _truthy(value(args[3]));
    if (column < 0 || column >= table.columns) {
      throw const _FormulaError('#REF!');
    }
    var selected = -1;
    for (var row = 0; row < table.rows; row++) {
      final comparison = _compare(table.at(row, 0), lookup);
      if (comparison == 0) {
        selected = row;
        break;
      }
      if (approximate && comparison <= 0) selected = row;
    }
    if (selected < 0) throw const _FormulaError('#N/A');
    return table.at(selected, column);
  }

  Object _hlookup(List<_Arg> args) {
    final table = rangeArg(args, 1);
    final lookup = value(args[0]);
    final row = _int(value(args[2])) - 1;
    final approximate = args.length < 4 || _truthy(value(args[3]));
    if (row < 0 || row >= table.rows) throw const _FormulaError('#REF!');
    var selected = -1;
    for (var column = 0; column < table.columns; column++) {
      final comparison = _compare(table.at(0, column), lookup);
      if (comparison == 0) {
        selected = column;
        break;
      }
      if (approximate && comparison <= 0) selected = column;
    }
    if (selected < 0) throw const _FormulaError('#N/A');
    return table.at(row, selected);
  }

  Object _xlookup(List<_Arg> args) {
    final lookup = value(args[0]);
    final search = rangeArg(args, 1);
    final result = rangeArg(args, 2);
    final fallback = args.length > 3 ? value(args[3]) : '#N/A';
    for (var i = 0; i < search.values.length; i++) {
      if (_matches(search.values[i], lookup)) {
        if (i >= result.values.length) throw const _FormulaError('#REF!');
        return result.values[i];
      }
    }
    if (_isError(fallback)) throw _FormulaError(fallback.toString());
    return fallback;
  }

  Object _index(List<_Arg> args) {
    final range = rangeArg(args, 0);
    final row = _int(value(args[1])) - 1;
    final column = args.length > 2 ? _int(value(args[2])) - 1 : 0;
    if (row < 0 || column < 0 || row >= range.rows || column >= range.columns) {
      throw const _FormulaError('#REF!');
    }
    return range.at(row, column);
  }

  Object _match(List<_Arg> args) {
    final lookup = value(args[0]);
    final range = rangeArg(args, 1);
    final approximate = args.length < 3 || _int(value(args[2])) != 0;
    var selected = -1;
    for (var i = 0; i < range.values.length; i++) {
      final comparison = _compare(range.values[i], lookup);
      if (comparison == 0) return (i + 1).toDouble();
      if (approximate && comparison <= 0) selected = i;
    }
    if (selected < 0) throw const _FormulaError('#N/A');
    return (selected + 1).toDouble();
  }

  Object _numericAggregate(
    List<_Arg> args,
    double Function(double, double) fn,
  ) {
    final values = flatten(args);
    if (values.isEmpty) throw const _FormulaError('#VALUE!');
    return values.map(_number).reduce(fn);
  }

  List<Object> flatten(List<_Arg> args) => [
    for (final arg in args)
      if (arg.value is _Range) ...(arg.value! as _Range).values else value(arg),
  ];

  Object value(_Arg arg) {
    if (arg.error != null) throw _FormulaError(arg.error!);
    final item = arg.value;
    if (item == null) throw const _FormulaError('#VALUE!');
    if (_isError(item)) throw _FormulaError(item.toString());
    if (item is _Range && item.values.length == 1) return item.values.single;
    return item;
  }

  _Range rangeArg(List<_Arg> args, int index) {
    if (index >= args.length || args[index].value is! _Range) {
      throw const _FormulaError('#VALUE!');
    }
    return args[index].value! as _Range;
  }

  _Token get peek => tokens[index];

  _Token advance() {
    final token = peek;
    if (index < tokens.length - 1) index++;
    return token;
  }

  bool match(_TokenKind kind) {
    if (peek.kind != kind) return false;
    advance();
    return true;
  }

  bool matchOperator(String operator) {
    if (peek.kind != _TokenKind.operator || peek.text != operator) return false;
    advance();
    return true;
  }

  void expect(_TokenKind kind) {
    if (!match(kind)) throw const _FormulaError('#VALUE!');
  }
}

final class _Arg {
  const _Arg.value(this.value) : error = null;
  const _Arg.error(this.error) : value = null;
  final Object? value;
  final String? error;
}

final class _Range {
  const _Range(this.values, {required this.start, required this.end});
  final List<Object> values;
  final String start;
  final String end;

  int get columns {
    final left = _addressPart(start);
    final right = _addressPart(end);
    return (_columnNumber(_columnPart(right)) -
            _columnNumber(_columnPart(left)) +
            1)
        .clamp(1, values.length);
  }

  int get rows => (values.length / columns).ceil();

  Object at(int row, int column) {
    final index = row * columns + column;
    if (index < 0 || index >= values.length) {
      throw const _FormulaError('#REF!');
    }
    return values[index];
  }
}

enum _TokenKind {
  number,
  string,
  identifier,
  operator,
  comma,
  leftParen,
  rightParen,
  end,
}

final class _Token {
  const _Token(this.kind, this.text);
  final _TokenKind kind;
  final String text;
}

final class _Tokenizer {
  const _Tokenizer(this.source);
  final String source;

  List<_Token> tokenize() {
    final result = <_Token>[];
    var index = 0;
    while (index < source.length) {
      final char = source[index];
      if (RegExp(r'\s').hasMatch(char)) {
        index++;
        continue;
      }
      if (char == '"') {
        final buffer = StringBuffer();
        index++;
        while (index < source.length) {
          if (source[index] == '"' &&
              (index + 1 >= source.length || source[index + 1] != '"')) {
            index++;
            break;
          }
          if (source[index] == '"' && index + 1 < source.length) {
            buffer.write('"');
            index += 2;
          } else {
            buffer.write(source[index++]);
          }
        }
        result.add(_Token(_TokenKind.string, buffer.toString()));
        continue;
      }
      if (RegExp(r'[0-9.]').hasMatch(char)) {
        final match = RegExp(
          r'(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?',
        ).matchAsPrefix(source, index);
        if (match == null) throw const _FormulaError('#VALUE!');
        result.add(_Token(_TokenKind.number, match.group(0)!));
        index = match.end;
        continue;
      }
      if (RegExp(r'[A-Za-z_$]').hasMatch(char) || char == "'") {
        var end = index;
        if (char == "'") {
          end = source.indexOf("'!", index);
          if (end < 0) throw const _FormulaError('#VALUE!');
          end += 2;
        }
        while (end < source.length && !_isDelimiter(source[end])) {
          end++;
        }
        result.add(_Token(_TokenKind.identifier, source.substring(index, end)));
        index = end;
        continue;
      }
      if (char == ',' || char == ';' || char == '(' || char == ')') {
        result.add(
          _Token(
            char == '('
                ? _TokenKind.leftParen
                : char == ')'
                ? _TokenKind.rightParen
                : _TokenKind.comma,
            char,
          ),
        );
        index++;
        continue;
      }
      final two = index + 1 < source.length
          ? source.substring(index, index + 2)
          : '';
      if (const {'<=', '>=', '<>'}.contains(two)) {
        result.add(_Token(_TokenKind.operator, two));
        index += 2;
        continue;
      }
      if (const {
        ':',
        '+',
        '-',
        '*',
        '/',
        '^',
        '&',
        '=',
        '<',
        '>',
      }.contains(char)) {
        result.add(_Token(_TokenKind.operator, char));
        index++;
        continue;
      }
      throw const _FormulaError('#VALUE!');
    }
    result.add(const _Token(_TokenKind.end, ''));
    return result;
  }
}

final class _FormulaError implements Exception {
  const _FormulaError(this.code);
  final String code;
}

bool _isCellReference(String value) => RegExp(
  r"^(?:(?:'[^']*(?:''[^']*)*'|[A-Za-z_][A-Za-z0-9_. ]*)!)?"
  r"\$?[A-Za-z]{1,3}\$?[0-9]+$",
).hasMatch(value);

bool _isNumeric(Object value) =>
    value is num ||
    (value is String && double.tryParse(value.replaceAll(',', '.')) != null);

bool _isError(Object value) => value is String && value.startsWith('#');

double _number(Object value) {
  if (value is _Range) {
    if (value.values.length != 1) throw const _FormulaError('#VALUE!');
    return _number(value.values.single);
  }
  if (value is num) return value.toDouble();
  if (value is String) {
    if (value.isEmpty) return 0;
    final parsed = double.tryParse(value.replaceAll(',', '.'));
    if (parsed != null) return parsed;
    if (_isError(value)) throw _FormulaError(value);
  }
  throw const _FormulaError('#VALUE!');
}

bool _truthy(Object value) {
  if (_isError(value)) throw _FormulaError(value.toString());
  if (value is bool) return value;
  if (_isNumeric(value)) return _number(value) != 0;
  return value.toString().isNotEmpty;
}

String _display(Object value) {
  if (value is double && value == value.roundToDouble()) {
    return value.toInt().toString();
  }
  return value.toString();
}

int _compare(Object left, Object right) {
  if (_isError(left)) throw _FormulaError(left.toString());
  if (_isError(right)) throw _FormulaError(right.toString());
  if (_isNumeric(left) && _isNumeric(right)) {
    return _number(left).compareTo(_number(right));
  }
  return _display(left).toLowerCase().compareTo(_display(right).toLowerCase());
}

bool _matches(Object value, Object criteria) {
  final text = _display(criteria);
  final match = RegExp(r'^(<=|>=|<>|=|<|>)(.*)$').firstMatch(text);
  final operator = match?.group(1) ?? '=';
  final expected = match?.group(2) ?? text;
  if (expected.contains('*') || expected.contains('?')) {
    final pattern =
        '^${RegExp.escape(expected).replaceAll(r'\*', '.*').replaceAll(r'\?', '.')}'
        r'$';
    final result = RegExp(
      pattern,
      caseSensitive: false,
    ).hasMatch(_display(value));
    return operator == '<>' ? !result : result;
  }
  final comparison = _compare(value, expected);
  return switch (operator) {
    '=' => comparison == 0,
    '<>' => comparison != 0,
    '<' => comparison < 0,
    '>' => comparison > 0,
    '<=' => comparison <= 0,
    '>=' => comparison >= 0,
    _ => false,
  };
}

int _int(Object value) => _number(value).round();

double _dateSerial(int year, int month, int day) => DateTime(
  year,
  month,
  day,
).difference(DateTime(1899, 12, 30)).inDays.toDouble();

String _addressPart(String value) {
  final bang = value.lastIndexOf('!');
  return bang < 0 ? value : value.substring(bang + 1);
}

String _columnPart(String address) =>
    RegExp(r'^[A-Za-z]+').firstMatch(address)?.group(0) ?? 'A';

int _columnNumber(String column) {
  var result = 0;
  for (final code in column.replaceAll(r'$', '').toUpperCase().codeUnits) {
    result = result * 26 + code - 64;
  }
  return result - 1;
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

String _unquoteSheet(String value) =>
    value.startsWith("'") && value.endsWith("'")
    ? value.substring(1, value.length - 1).replaceAll("''", "'")
    : value;

bool _isDelimiter(String char) =>
    RegExp(r'\s').hasMatch(char) || ',;():+-*/^&=<>'.contains(char);

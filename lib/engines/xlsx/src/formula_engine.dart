/// A deliberately small, dependency-free Excel formula evaluator.
///
/// It covers the functions promised by the product requirements and keeps
/// unsupported expressions visible as Excel-style errors instead of silently
/// showing a wrong value.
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
      final parser = _FormulaParser(
        source,
        readCell: readCell,
        readRange: readRange,
      );
      final value = parser.parse();
      return value;
    } on _FormulaFailure catch (error) {
      return error.code;
    } on Object {
      return '#VALUE!';
    }
  }
}

final class _FormulaParser {
  _FormulaParser(
    String source, {
    required this.readCell,
    required this.readRange,
  }) : _tokens = _Tokenizer(source).tokenize();

  final List<_Token> _tokens;
  final Object Function(String address) readCell;
  final List<Object> Function(String start, String end) readRange;
  var _index = 0;

  Object parse() {
    final value = _comparison();
    if (!_match(_TokenKind.end)) throw const _FormulaFailure('#VALUE!');
    return value;
  }

  Object _comparison() {
    var left = _concat();
    while (_peek.kind == _TokenKind.operator &&
        const {'=', '<>', '<', '>', '<=', '>='}.contains(_peek.text)) {
      final operator = _advance().text;
      final right = _concat();
      final compared = _compare(left, right);
      left = switch (operator) {
        '=' => compared == 0,
        '<>' => compared != 0,
        '<' => compared < 0,
        '>' => compared > 0,
        '<=' => compared <= 0,
        '>=' => compared >= 0,
        _ => throw const _FormulaFailure('#VALUE!'),
      };
    }
    return left;
  }

  Object _concat() {
    var left = _additive();
    while (_matchOperator('&')) {
      left = '${_display(left)}${_display(_additive())}';
    }
    return left;
  }

  Object _additive() {
    var left = _multiplicative();
    while (_peek.kind == _TokenKind.operator &&
        const {'+', '-'}.contains(_peek.text)) {
      final operator = _advance().text;
      final right = _multiplicative();
      final a = _number(left);
      final b = _number(right);
      left = operator == '+' ? a + b : a - b;
    }
    return left;
  }

  Object _multiplicative() {
    var left = _unary();
    while (_peek.kind == _TokenKind.operator &&
        const {'*', '/'}.contains(_peek.text)) {
      final operator = _advance().text;
      final right = _unary();
      final a = _number(left);
      final b = _number(right);
      if (operator == '/' && b == 0) throw const _FormulaFailure('#DIV/0!');
      left = operator == '*' ? a * b : a / b;
    }
    return left;
  }

  Object _unary() {
    if (_matchOperator('+')) return _number(_unary());
    if (_matchOperator('-')) return -_number(_unary());
    return _primary();
  }

  Object _primary() {
    final token = _advance();
    switch (token.kind) {
      case _TokenKind.number:
        return double.parse(token.text);
      case _TokenKind.string:
        return token.text;
      case _TokenKind.identifier:
        if (_match(_TokenKind.leftParen)) return _function(token.text);
        if (token.text.toUpperCase() == 'TRUE') return true;
        if (token.text.toUpperCase() == 'FALSE') return false;
        if (!_isCellReference(token.text)) {
          throw const _FormulaFailure('#NAME?');
        }
        if (_matchOperator(':')) {
          final end = _advance();
          if (end.kind != _TokenKind.identifier ||
              !_isCellReference(end.text)) {
            throw const _FormulaFailure('#REF!');
          }
          return _RangeValue(readRange(token.text, end.text));
        }
        return readCell(token.text);
      case _TokenKind.leftParen:
        final value = _comparison();
        _expect(_TokenKind.rightParen);
        return value;
      case _TokenKind.end:
      case _TokenKind.operator:
      case _TokenKind.comma:
      case _TokenKind.rightParen:
        throw const _FormulaFailure('#VALUE!');
    }
  }

  Object _function(String name) {
    final args = <Object>[];
    if (!_match(_TokenKind.rightParen)) {
      do {
        args.add(_comparison());
      } while (_match(_TokenKind.comma));
      _expect(_TokenKind.rightParen);
    }
    final upper = name.toUpperCase();
    final values = <Object>[
      for (final arg in args)
        if (arg is _RangeValue) ...arg.values else arg,
    ];
    switch (upper) {
      case 'SUM':
        return values.fold<double>(0, (sum, value) => sum + _number(value));
      case 'AVERAGE':
        if (values.isEmpty) throw const _FormulaFailure('#DIV/0!');
        return values.fold<double>(0, (sum, value) => sum + _number(value)) /
            values.length;
      case 'COUNT':
        return values.where((value) => _isNumeric(value)).length.toDouble();
      case 'MIN':
        if (values.isEmpty) throw const _FormulaFailure('#VALUE!');
        return values.map(_number).reduce((a, b) => a < b ? a : b);
      case 'MAX':
        if (values.isEmpty) throw const _FormulaFailure('#VALUE!');
        return values.map(_number).reduce((a, b) => a > b ? a : b);
      case 'IF':
        if (args.length < 2 || args.length > 3) {
          throw const _FormulaFailure('#VALUE!');
        }
        return _truthy(args[0])
            ? args[1]
            : (args.length == 3 ? args[2] : false);
      case 'AND':
        return values.every(_truthy);
      case 'OR':
        return values.any(_truthy);
      case 'ROUND':
        if (args.isEmpty) throw const _FormulaFailure('#VALUE!');
        final places = args.length > 1 ? _number(args[1]).round() : 0;
        final factor = _pow10(places);
        return (_number(args[0]) * factor).round() / factor;
      case 'CONCAT':
        return args.map(_display).join();
      default:
        throw const _FormulaFailure('#NAME?');
    }
  }

  _Token get _peek => _tokens[_index];

  _Token _advance() {
    final token = _peek;
    if (_index < _tokens.length - 1) _index += 1;
    return token;
  }

  bool _match(_TokenKind kind) {
    if (_peek.kind != kind) return false;
    _advance();
    return true;
  }

  bool _matchOperator(String operator) {
    if (_peek.kind != _TokenKind.operator || _peek.text != operator) {
      return false;
    }
    _advance();
    return true;
  }

  void _expect(_TokenKind kind) {
    if (!_match(kind)) throw const _FormulaFailure('#VALUE!');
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
    final tokens = <_Token>[];
    var index = 0;
    while (index < source.length) {
      final char = source[index];
      if (RegExp(r'\s').hasMatch(char)) {
        index += 1;
        continue;
      }
      if (char == '"') {
        final end = source.indexOf('"', index + 1);
        if (end < 0) throw const _FormulaFailure('#VALUE!');
        tokens.add(_Token(_TokenKind.string, source.substring(index + 1, end)));
        index = end + 1;
        continue;
      }
      if (RegExp(r'[0-9.]').hasMatch(char)) {
        final match = RegExp(
          r'[0-9]+(?:\.[0-9]+)?',
        ).matchAsPrefix(source, index);
        if (match == null) throw const _FormulaFailure('#VALUE!');
        tokens.add(_Token(_TokenKind.number, match.group(0)!));
        index = match.end;
        continue;
      }
      if (RegExp(r'[A-Za-z_]').hasMatch(char)) {
        final match = RegExp(
          r'[A-Za-z_][A-Za-z0-9_]*',
        ).matchAsPrefix(source, index)!;
        tokens.add(_Token(_TokenKind.identifier, match.group(0)!));
        index = match.end;
        continue;
      }
      if (char == ',' || char == '(' || char == ')') {
        tokens.add(
          _Token(switch (char) {
            ',' => _TokenKind.comma,
            '(' => _TokenKind.leftParen,
            _ => _TokenKind.rightParen,
          }, char),
        );
        index += 1;
        continue;
      }
      final two = index + 1 < source.length
          ? source.substring(index, index + 2)
          : '';
      if (const {'<=', '>=', '<>'}.contains(two)) {
        tokens.add(_Token(_TokenKind.operator, two));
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
        tokens.add(_Token(_TokenKind.operator, char));
        index += 1;
        continue;
      }
      throw const _FormulaFailure('#VALUE!');
    }
    tokens.add(const _Token(_TokenKind.end, ''));
    return tokens;
  }
}

final class _RangeValue {
  const _RangeValue(this.values);

  final List<Object> values;
}

final class _FormulaFailure implements Exception {
  const _FormulaFailure(this.code);

  final String code;
}

bool _isCellReference(String value) =>
    RegExp(r'^\$?[A-Za-z]{1,3}\$?[0-9]+$').hasMatch(value);

bool _isNumeric(Object value) =>
    value is num ||
    (value is String && double.tryParse(value.replaceAll(',', '.')) != null);

double _number(Object value) {
  if (value is _RangeValue) {
    if (value.values.length != 1) throw const _FormulaFailure('#VALUE!');
    return _number(value.values.single);
  }
  if (value is num) return value.toDouble();
  if (value is String) {
    final parsed = double.tryParse(value.replaceAll(',', '.'));
    if (parsed != null) return parsed;
    if (value.startsWith('#')) throw _FormulaFailure(value);
  }
  throw const _FormulaFailure('#VALUE!');
}

bool _truthy(Object value) {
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
  if (_isNumeric(left) && _isNumeric(right)) {
    return _number(left).compareTo(_number(right));
  }
  return _display(left).compareTo(_display(right));
}

double _pow10(int places) {
  var result = 1.0;
  if (places >= 0) {
    for (var i = 0; i < places; i++) {
      result *= 10;
    }
  } else {
    for (var i = 0; i > places; i--) {
      result /= 10;
    }
  }
  return result;
}

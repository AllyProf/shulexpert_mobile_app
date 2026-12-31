import 'dart:math' as math;

String formatNumber(num value) {
  final v = value.toDouble();
  if (v.isNaN || v.isInfinite) return 'Undefined';
  if (v.abs() < 1e-12) return '0';
  if (v.abs() >= 1e12 || v.abs() < 1e-6) {
    return v.toStringAsExponential(6).replaceFirst(RegExp(r'\.?0+(?=e)'), '');
  }
  return v
      .toStringAsFixed(8)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

double? parseNumber(String text) {
  final v = double.tryParse(text.trim().replaceAll(',', '.'));
  if (v == null || !v.isFinite) return null;
  return v;
}

/// Recursive-descent parser for scientific expressions.
class MathExpression {
  final List<String> _tokens;
  final bool degrees;
  final Map<String, double> variables;
  int _pos = 0;

  MathExpression._(this._tokens, this.degrees, this.variables);

  static double evaluate(
    String input, {
    bool degrees = true,
    Map<String, double> variables = const {},
  }) {
    final text = input
        .replaceAll('×', '*')
        .replaceAll('÷', '/')
        .replaceAll('−', '-')
        .replaceAll('√', 'sqrt')
        .replaceAll('π', 'pi');
    final tokens = <String>[];
    final pattern = RegExp(
      r'\s*(?:(\d+(?:\.\d*)?|\.\d+)(?:[eE]([+-]?\d+))?|([a-zA-Z]+)|(.))',
    );
    for (final m in pattern.allMatches(text)) {
      if (m.group(0)!.trim().isEmpty) continue;
      tokens.add(m.group(0)!.trim());
    }
    if (tokens.isEmpty) throw const FormatException('Enter an expression');
    final parser = MathExpression._(tokens, degrees, variables);
    final result = parser._expression();
    if (parser._pos != tokens.length) {
      throw FormatException('Unexpected "${tokens[parser._pos]}"');
    }
    if (!result.isFinite) {
      throw const FormatException('Result is undefined');
    }
    return result;
  }

  String? get _peek => _pos < _tokens.length ? _tokens[_pos] : null;

  bool _take(String token) {
    if (_peek == token) {
      _pos++;
      return true;
    }
    return false;
  }

  double _expression() {
    var value = _term();
    while (true) {
      if (_take('+')) {
        value += _term();
      } else if (_take('-')) {
        value -= _term();
      } else {
        return value;
      }
    }
  }

  bool _startsPrimary() {
    final t = _peek;
    if (t == null) return false;
    return t == '(' || RegExp(r'^(?:\d|\.|[a-zA-Z])').hasMatch(t);
  }

  double _term() {
    var value = _unary();
    while (true) {
      if (_take('*')) {
        value *= _unary();
      } else if (_take('/')) {
        final divisor = _unary();
        if (divisor == 0) {
          throw const FormatException('Cannot divide by zero');
        }
        value /= divisor;
      } else if (_startsPrimary()) {
        value *= _power();
      } else {
        return value;
      }
    }
  }

  double _unary() {
    if (_take('+')) return _unary();
    if (_take('-')) return -_unary();
    return _power();
  }

  double _power() {
    final base = _postfix();
    if (_take('^')) {
      final exponent = _unary();
      return math.pow(base, exponent).toDouble();
    }
    return base;
  }

  double _postfix() {
    var value = _primary();
    while (true) {
      if (_take('!')) {
        value = factorial(value);
      } else if (_take('%')) {
        value /= 100;
      } else {
        return value;
      }
    }
  }

  double _primary() {
    final t = _peek;
    if (t == null) throw const FormatException('Incomplete expression');
    _pos++;
    if (t == '(') {
      final value = _expression();
      if (!_take(')')) throw const FormatException('Missing closing bracket');
      return value;
    }
    final number = double.tryParse(t);
    if (number != null) return number;
    final name = t.toLowerCase();
    if (variables.containsKey(name)) return variables[name]!;
    if (name == 'pi') return math.pi;
    if (name == 'e') return math.e;

    const functions = {
      'sin',
      'cos',
      'tan',
      'asin',
      'acos',
      'atan',
      'sinh',
      'cosh',
      'tanh',
      'sqrt',
      'cbrt',
      'ln',
      'log',
      'abs',
      'exp',
    };
    if (!functions.contains(name)) {
      throw FormatException('Unknown value "$t"');
    }
    // sqrt2 and sqrt(2) are both accepted.
    final arg = _take('(') ? _closeAfterExpression() : _power();
    final angle = degrees ? arg * math.pi / 180 : arg;
    double inverse(double v) => degrees ? v * 180 / math.pi : v;

    switch (name) {
      case 'sin':
        return math.sin(angle);
      case 'cos':
        return math.cos(angle);
      case 'tan':
        if (math.cos(angle).abs() < 1e-12) {
          throw const FormatException('Tangent is undefined');
        }
        return math.tan(angle);
      case 'asin':
        return inverse(math.asin(arg));
      case 'acos':
        return inverse(math.acos(arg));
      case 'atan':
        return inverse(math.atan(arg));
      case 'sinh':
        return (math.exp(arg) - math.exp(-arg)) / 2;
      case 'cosh':
        return (math.exp(arg) + math.exp(-arg)) / 2;
      case 'tanh':
        final a = math.exp(arg), b = math.exp(-arg);
        return (a - b) / (a + b);
      case 'sqrt':
        if (arg < 0) {
          throw const FormatException('Square root of a negative number');
        }
        return math.sqrt(arg);
      case 'cbrt':
        return arg < 0
            ? -math.pow(-arg, 1 / 3).toDouble()
            : math.pow(arg, 1 / 3).toDouble();
      case 'ln':
        if (arg <= 0) {
          throw const FormatException('Logarithm needs a positive number');
        }
        return math.log(arg);
      case 'log':
        if (arg <= 0) {
          throw const FormatException('Logarithm needs a positive number');
        }
        return math.log(arg) / math.ln10;
      case 'abs':
        return arg.abs();
      case 'exp':
        return math.exp(arg);
    }
    throw FormatException('Unknown function "$t"');
  }

  double _closeAfterExpression() {
    final value = _expression();
    if (!_take(')')) throw const FormatException('Missing closing bracket');
    return value;
  }

  static double factorial(double n) {
    if (n < 0 || n != n.roundToDouble() || n > 170) {
      throw const FormatException(
        'Factorial needs a whole number from 0 to 170',
      );
    }
    var result = 1.0;
    for (var i = 2; i <= n; i++) {
      result *= i;
    }
    return result;
  }
}

class Calculus {
  static double derivative(String f, double x) {
    double at(double v) =>
        MathExpression.evaluate(f, degrees: false, variables: {'x': v});
    final h = 1e-4 * math.max(1, x.abs());
    return (at(x - 2 * h) - 8 * at(x - h) + 8 * at(x + h) - at(x + 2 * h)) /
        (12 * h);
  }

  static double integrate(String f, double a, double b) {
    if (a == b) return 0;
    const n = 1000;
    final h = (b - a) / n;
    double at(double x) =>
        MathExpression.evaluate(f, degrees: false, variables: {'x': x});
    var sum = at(a) + at(b);
    for (var i = 1; i < n; i++) {
      sum += at(a + i * h) * (i.isOdd ? 4 : 2);
    }
    return sum * h / 3;
  }

  static double limit(String f, double x) {
    double at(double v) =>
        MathExpression.evaluate(f, degrees: false, variables: {'x': v});
    double? left, right;
    try {
      left = at(x - 1e-5);
    } catch (_) {}
    try {
      right = at(x + 1e-5);
    } catch (_) {}
    if (left == null && right == null) {
      throw const FormatException('Limit could not be determined');
    }
    if (left != null && right != null) {
      if ((left - right).abs() > 1e-2 * math.max(1, left.abs())) {
        throw const FormatException(
          'The two-sided limit does not appear to exist',
        );
      }
      return (left + right) / 2;
    }
    return left ?? right!;
  }
}

/// Tiny arithmetic evaluator for the amount keypad: + - × ÷ with precedence
/// and decimals. Returns null for incomplete or invalid input.
class Calculator {
  Calculator._();

  static const operators = {'+', '-', '×', '÷'};

  static bool hasOperator(String expr) {
    for (var i = 1; i < expr.length; i++) {
      if (operators.contains(expr[i])) return true;
    }
    return false;
  }

  static double? evaluate(String expr) {
    final tokens = _tokenize(expr.replaceAll('*', '×').replaceAll('/', '÷'));
    if (tokens == null || tokens.isEmpty) return null;
    // Drop a trailing operator so "12+" previews as 12.
    if (operators.contains(tokens.last)) tokens.removeLast();
    if (tokens.isEmpty) return null;

    // First pass: × and ÷.
    final pass = <Object>[];
    var i = 0;
    while (i < tokens.length) {
      final t = tokens[i];
      if ((t == '×' || t == '÷') && pass.isNotEmpty) {
        final left = pass.removeLast() as double;
        if (i + 1 >= tokens.length) return null;
        final right = tokens[i + 1];
        if (right is! double) return null;
        if (t == '÷' && right == 0) return null;
        pass.add(t == '×' ? left * right : left / right);
        i += 2;
      } else {
        pass.add(t);
        i++;
      }
    }
    // Second pass: + and -.
    if (pass.first is! double) return null;
    var result = pass.first as double;
    for (var j = 1; j < pass.length; j += 2) {
      if (j + 1 >= pass.length) return null;
      final op = pass[j];
      final v = pass[j + 1];
      if (v is! double) return null;
      result = op == '+' ? result + v : result - v;
    }
    if (result.isNaN || result.isInfinite) return null;
    return result;
  }

  static List<Object>? _tokenize(String expr) {
    final tokens = <Object>[];
    final buf = StringBuffer();
    void flush() {
      if (buf.isEmpty) return;
      final v = double.tryParse(buf.toString());
      buf.clear();
      if (v == null) throw const FormatException();
      tokens.add(v);
    }

    try {
      for (final ch in expr.split('')) {
        if (ch == ' ' || ch == ',') continue;
        if (operators.contains(ch)) {
          // Leading minus belongs to the number.
          if (ch == '-' &&
              buf.isEmpty &&
              (tokens.isEmpty || tokens.last is String)) {
            buf.write('-');
            continue;
          }
          flush();
          if (tokens.isEmpty || tokens.last is String) return null;
          tokens.add(ch);
        } else if (RegExp(r'[0-9.]').hasMatch(ch)) {
          buf.write(ch);
        } else {
          return null;
        }
      }
      flush();
    } on FormatException {
      return null;
    }
    return tokens;
  }
}

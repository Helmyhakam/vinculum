import '../editor/slots.dart';
import '../errors.dart';
import '../number/rational.dart';
import 'ast.dart';

class ParseOptions {
  const ParseOptions({
    this.implicitBindsTighter = true,
    this.ignoreTrailingOperators = true,
  });

  /// true: 1÷2π = 1/(2π). false: 1÷2π = (1/2)π.
  final bool implicitBindsTighter;
  final bool ignoreTrailingOperators;
}

Expr parseRow(SlotRow row, [ParseOptions options = const ParseOptions()]) {
  var atoms = row.atoms;
  if (options.ignoreTrailingOperators) {
    var end = atoms.length;
    while (end > 0) {
      final a = atoms[end - 1];
      if (a is! Sym || (a.token != '+' && a.token != '-')) break;
      end--;
    }
    atoms = atoms.sublist(0, end);
  }
  return _Parser(atoms, options, 0).complete();
}

class _Parser {
  _Parser(this.atoms, this.options, this.depth);

  static const maxDepth = 64;
  static final _digit = RegExp(r'^[0-9.]$');
  static final _name = RegExp(r'^([a-z]|π|ℯ|Ans|PreAns)$');

  final List<Atom> atoms;
  final ParseOptions options;
  int depth;
  int pos = 0;

  String? get token {
    if (pos >= atoms.length) return null;
    final a = atoms[pos];
    return a is Sym ? a.token : null;
  }

  Never fail(String message) =>
      throw MathError(MathErrorKind.syntax, message);

  bool eat(String t) {
    if (token != t) return false;
    pos++;
    return true;
  }

  Expr complete() {
    if (depth > maxDepth) fail('Nested too deeply');
    final result = expression();
    if (pos < atoms.length) fail('Unexpected "${atoms[pos].toText()}"');
    return result;
  }

  Expr expression() {
    var left = term();
    while (token == '+' || token == '-') {
      final op = atoms[pos++].toText() == '+' ? 'add' : 'sub';
      left = Apply(op, [left, term()]);
    }
    return left;
  }

  Expr term() {
    const operators = {
      '×': 'mul', '÷': 'div', 'mod': 'mod', 'nPr': 'npr', 'nCr': 'ncr',
    };
    var left = factor();
    while (true) {
      final op = operators[token];
      if (op != null) {
        pos++;
        left = Apply(op, [left, factor()]);
      } else if (!options.implicitBindsTighter && startsOperand) {
        left = Apply('mul', [left, unary()]);
      } else {
        return left;
      }
    }
  }

  Expr factor() {
    var result = unary();
    while (options.implicitBindsTighter && startsOperand) {
      result = Apply('mul', [result, unary()]);
    }
    return result;
  }

  bool get startsOperand {
    if (pos >= atoms.length) return false;
    final a = atoms[pos];
    if (a is Template) return a.kind != TemplateKind.power;
    final t = (a as Sym).token;
    return t.endsWith('(') || _digit.hasMatch(t) || _name.hasMatch(t);
  }

  Expr unary() {
    if (++depth > maxDepth) fail('Nested too deeply');
    final Expr result;
    if (eat('-')) {
      result = Apply('neg', [unary()]);
    } else if (eat('+')) {
      result = unary();
    } else {
      result = postfix();
    }
    depth--;
    return result;
  }

  Expr postfix() {
    var result = primary();
    while (true) {
      final a = pos < atoms.length ? atoms[pos] : null;
      if (eat('!')) {
        result = Apply('fact', [result]);
      } else if (eat('%')) {
        result = Apply('percent', [result]);
      } else if (eat('^')) {
        result = Apply('pow', [result, unary()]);
      } else if (a is Template && a.kind == TemplateKind.power) {
        pos++;
        result = Apply('pow', [result, slot(a, 0)]);
      } else {
        return result;
      }
    }
  }

  Expr slot(Template t, int i) {
    if (t.slots[i].atoms.isEmpty) fail('Empty box');
    return _Parser(t.slots[i].atoms, options, depth + 1).complete();
  }

  Expr primary() {
    if (pos >= atoms.length) fail('Incomplete expression');
    final a = atoms[pos];
    if (a is Template) {
      pos++;
      final args = [for (var i = 0; i < a.slots.length; i++) slot(a, i)];
      return switch (a.kind) {
        TemplateKind.fraction => Apply('div', args),
        TemplateKind.mixed =>
          Apply('add', [args[0], Apply('div', args.sublist(1))]),
        TemplateKind.power => fail('Power needs a base'),
        TemplateKind.logBase => Apply('log', args),
        TemplateKind.derivative => Apply('deriv', args),
        _ => Apply(a.kind.name, args),
      };
    }
    final t = (a as Sym).token;
    if (_digit.hasMatch(t)) return number();
    pos++;
    if (_name.hasMatch(t)) return Name(t);
    if (t == '(') {
      final inner = expression();
      close();
      return inner;
    }
    if (t.endsWith('(')) {
      final args = [expression()];
      while (eat(',')) {
        args.add(expression());
      }
      close();
      return Apply(t.substring(0, t.length - 1), args);
    }
    fail('Unexpected "$t"');
  }

  /// A missing ")" is accepted only at the end of the row.
  void close() {
    if (!eat(')') && pos < atoms.length) fail('Expected ")"');
  }

  String digits() {
    final out = StringBuffer();
    while (token != null && _digit.hasMatch(token!)) {
      out.write(token);
      pos++;
    }
    return out.toString();
  }

  Expr number() {
    var text = digits();
    if (eat('ᴇ')) {
      final sign = eat('-') ? '-' : '';
      if (sign.isEmpty) eat('+');
      text = '${text}e$sign${digits()}';
    }
    return Num(Rational.parse(text));
  }
}

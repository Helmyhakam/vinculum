import '../editor/slots.dart';
import '../parser/ast.dart';

/// Plain text that `lex` and `parseRow` can read back.
String printExpr(Expr e) => _print(e, 0);

String _print(Expr e, int min) {
  final (String text, int level) = switch (e) {
    Num(:final value) => (
        '$value',
        value.isNegative || !value.isInteger ? 2 : 5
      ),
    Name(:final name) => (Sym(name).toText(), 5),
    Apply(:final op, args: [final a, final b])
        when op == 'add' || op == 'sub' =>
      ('${_print(a, 1)}${op == 'add' ? '+' : '-'}${_print(b, 2)}', 1),
    Apply(:final op, args: [final a, final b])
        when op == 'mul' || op == 'div' =>
      ('${_print(a, 2)}${op == 'mul' ? '*' : '/'}${_print(b, 3)}', 2),
    Apply(op: 'pow', args: [final a, final b]) => (
        '${_print(a, 5)}^${_print(b, 5)}',
        4
      ),
    Apply(op: 'neg', args: [final a]) => ('-${_print(a, 2)}', 1),
    Apply(op: 'fact', args: [final a]) => ('${_print(a, 5)}!', 5),
    Apply(op: 'percent', args: [final a]) => ('${_print(a, 5)}%', 5),
    Apply(:final op, :final args) => (
        '$op(${args.map((a) => _print(a, 0)).join(',')})',
        5
      ),
  };
  return level < min ? '($text)' : text;
}

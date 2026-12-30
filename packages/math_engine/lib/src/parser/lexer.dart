import '../editor/slots.dart';
import '../errors.dart';

const functionNames = [
  'sin', 'cos', 'tan', 'asin', 'acos', 'atan', 'cot', 'acot',
  'sinh', 'cosh', 'tanh', 'asinh', 'acosh', 'atanh',
  'ln', 'log', 'exp', 'sqrt', 'cbrt', 'root', 'abs',
  'gcd', 'lcm', 'floor', 'ceil', 'sum', 'product', 'integral', 'deriv',
];

const maxInputLength = 2000;

/// Turns pasted plain text into an editable row.
SlotRow lex(String text) {
  if (text.length > maxInputLength) {
    throw const MathError(MathErrorKind.overflow, 'Input is too long');
  }
  final source = text.replaceAll('*', '×').replaceAll('/', '÷')
      .replaceAll('−', '-').replaceAll(RegExp(r'\s'), '');
  const words = {
    'var_e': 'e', 'PreAns': 'PreAns', 'Ans': 'Ans', 'nPr': 'nPr',
    'nCr': 'nCr', 'mod': 'mod', 'pi': 'π', 'e': 'ℯ',
  };
  final exponent = RegExp(r'[eE](?=[+-]?\d)');
  final single = RegExp(r'^[0-9.+\-×÷^!%(),πabcdfmtxyz]$');
  final out = <Atom>[];
  var i = 0;

  bool take(String word, String token) {
    if (!source.startsWith(word, i)) return false;
    out.add(Sym(token));
    i += word.length;
    return true;
  }

  while (i < source.length) {
    final afterDigit = i > 0 && RegExp(r'[\d.]').hasMatch(source[i - 1]);
    if (afterDigit && exponent.matchAsPrefix(source, i) != null) {
      out.add(Sym('ᴇ'));
      i++;
    } else if (functionNames.any((f) => take('$f(', '$f('))) {
      continue;
    } else if (words.entries.any((w) => take(w.key, w.value))) {
      continue;
    } else if (single.hasMatch(source[i])) {
      out.add(Sym(source[i]));
      i++;
    } else {
      throw MathError(MathErrorKind.syntax, 'Unexpected "${source[i]}"');
    }
  }
  return SlotRow(out);
}

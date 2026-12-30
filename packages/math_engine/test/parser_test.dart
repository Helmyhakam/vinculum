import 'package:math_engine/math_engine.dart';
import 'package:test/test.dart';

String p(String s, [ParseOptions o = const ParseOptions()]) =>
    parseRow(lex(s), o).toString();

void main() {
  test('precedence', () {
    expect(p('1+2*3'), '(add 1 (mul 2 3))');
    expect(p('-2^2'), '(neg (pow 2 2))');
    expect(p('2^-1'), '(pow 2 (neg 1))');
  });

  test('implicit multiplication setting', () {
    expect(p('1/2pi'), '(div 1 (mul 2 π))');
    expect(p('1/2pi', const ParseOptions(implicitBindsTighter: false)),
        '(mul (div 1 2) π)');
  });

  test('functions, constants and forgiving input', () {
    expect(p('cos(30'), '(cos 30)');
    expect(p('log(2,8)+'), '(log 2 8)');
    expect(p('1.5e-3'), '3/2000');
    expect(p('2e'), '(mul 2 ℯ)');
  });

  test('bad input', () {
    for (final s in ['', '2)', '1..2', '×3', '${'(' * 100}1', 'q']) {
      expect(() => p(s), throwsA(isA<MathError>()), reason: s);
    }
  });

  test('fraction captures the number and round-trips', () {
    final e = Editor()
      ..insert('1')
      ..insert('2')
      ..insertTemplate(TemplateKind.fraction)
      ..insert('5');
    expect(parseRow(e.root).toString(), '(div 12 5)');
    expect(parseRow(lex(e.root.toText())).toString(), '(div 12 5)');
    expect(e.moveVertical(up: true), isTrue);
    expect(e.path.single.slot, 0);
  });

  test('cursor and backspace', () {
    final e = Editor()
      ..insert('x')
      ..insertTemplate(TemplateKind.power, fill: ['2']);
    expect(parseRow(e.root).toString(), '(pow x 2)');
    e.backspace(); // enters the exponent
    e.backspace(); // deletes 2
    e.backspace(); // removes the empty template
    expect(e.root.toText(), 'x');
    e
      ..insertTemplate(TemplateKind.sqrt)
      ..insert('9')
      ..moveRight()
      ..insert('+');
    expect(e.path, isEmpty);
    expect(e.root.toText(), 'xsqrt(9)+');
  });
}

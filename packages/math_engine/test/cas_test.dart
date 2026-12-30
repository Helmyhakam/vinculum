import 'package:math_engine/math_engine.dart';
import 'package:test/test.dart';

Expr read(String s) => parseRow(lex(s));

double at(Expr e, double x, AngleUnit unit) {
  final session = Session(angleUnit: unit)
    ..variables['x'] = Value.approx(x);
  return Evaluator(session).evaluate(e).toDouble();
}

void main() {
  String simple(String s) => printExpr(Cas().simplify(read(s)));
  String expanded(Expr e) => printExpr(Cas().expand(e));

  test('simplify and expand', () {
    expect(simple('x+x+2x'), '4*x');
    expect(simple('(x+1)/(x+1)'), '1');
    expect(expanded(read('(x+1)^2')), 'x^2+2*x+1');
  });

  test('factor', () {
    for (final s in ['x^2-5x+6', 'x^4+5x^2+6', '2x^3-4x^2+2x', 'x^4+4']) {
      final factored = Cas().factor(read(s));
      expect(expanded(factored), expanded(read(s)), reason: s);
      expect(printExpr(factored), contains('('), reason: s);
    }
  });

  test('derivative and integral agree with numbers', () {
    const cases = [
      'x^3-2x', 'sin(x)', 'cos(3x+1)', '2x*cos(x^2)', 'x*(x^2+1)^3',
      'sin(x)*cos(x)', '1/(x^2+1)', 'x^2*exp(x)', 'x*sin(2x)',
      'ln(x)', 'sqrt(2x+1)', '1/(3x+2)', '(x+1)*(x+2)',
    ];
    const h = 1e-5;
    for (final unit in [AngleUnit.radian, AngleUnit.degree]) {
      for (final s in cases) {
        final f = read(s);
        final anti = Cas(angleUnit: unit).integrate(f);
        final slope =
            (at(anti, 0.7 + h, unit) - at(anti, 0.7 - h, unit)) / (2 * h);
        expect(slope, closeTo(at(f, 0.7, unit), 1e-4), reason: '$s $unit');
        final derived = Cas(angleUnit: unit).differentiate(f);
        final expected =
            (at(f, 0.7 + h, unit) - at(f, 0.7 - h, unit)) / (2 * h);
        expect(at(derived, 0.7, unit), closeTo(expected, 1e-4),
            reason: '$s $unit');
      }
    }
  });

  test('unsupported input is reported', () {
    expect(() => Cas().integrate(read('exp(x^2)')), throwsA(isA<MathError>()));
    expect(() => Cas().factor(read('x*y+1')), throwsA(isA<MathError>()));
  });
}

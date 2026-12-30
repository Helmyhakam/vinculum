import 'package:math_engine/math_engine.dart';
import 'package:test/test.dart';

void main() {
  late Session session;
  setUp(() => session = Session());

  Value run(String s) => Evaluator(session).evaluate(parseRow(lex(s)));
  String exact(String s) => (run(s) as ExactValue).surd.toText();
  String dec(String s) => run(s).toDecimal();

  test('exact trig and inverses', () {
    expect(exact('cos(30)'), '√3/2');
    expect(exact('tan(15)'), '2-√3');
    expect(dec('sin(180)'), '0');
    expect(dec('asin(0.5)'), '30');
    session.angleUnit = AngleUnit.radian;
    expect(exact('asin(0.5)'), 'π/6');
    expect(dec('sin(pi)'), '0');
  });

  test('values from the spec', () {
    expect(exact('sqrt(490)/100000000'), '7√10/100000000');
    expect(dec('sqrt(2)/2+sqrt(2+sqrt(2+sqrt(2+sqrt(2))))'), '2.697476235');
  });

  test('functions', () {
    expect(dec('log(2,8)'), '3');
    expect(dec('root(3,-8)'), '-2');
    expect(dec('5!+5nCr2+7mod3'), '131');
    expect(dec('sum(x,1,100)'), '5050');
    expect(dec('integral(x^2,0,3)'), '9');
    expect(dec('deriv(x^2,3)'), '6');
  });

  test('percent setting and memory', () {
    expect(dec('100+20%'), '120');
    session.percentOfLeft = false;
    expect(dec('100+20%'), '100.2');
    session.commit(run('6'));
    session.variables['a'] = run('7');
    expect(dec('a*Ans'), '42');
  });

  test('errors and limits', () {
    for (final s in ['tan(90)', 'ln(0)', 'asin(2)', '1/0', '1001!']) {
      expect(() => run(s), throwsA(isA<MathError>()), reason: s);
    }
    expect(
        () => Evaluator(session, EvalBudget(maxSteps: 50))
            .evaluate(parseRow(lex('sum(x,1,1000)'))),
        throwsA(isA<MathError>()));
  });
}

import 'package:math_engine/math_engine.dart';
import 'package:test/test.dart';

Matcher throwsKind(MathErrorKind kind) =>
    throwsA(isA<MathError>().having((e) => e.kind, 'kind', kind));

void main() {
  late EvalBudget budget;
  setUp(() => budget = EvalBudget());

  Value n(String s) => Value.parse(s);
  String exact(Value v) => (v as ExactValue).surd.toText();

  test('decimals are exact', () {
    final sum = n('0.1').add(n('0.2'));
    expect(exact(sum), '3/10');
    expect(sum.toDecimal(), '0.3');
    expect(formatDouble(0.1 + 0.2), '0.3');
  });

  test('rounding', () {
    expect(n('2').divide(n('3'), budget).toDecimal(), '0.6666666667');
    expect(
        formatRational(Rational.fromInt(3629, 1350), digits: 15),
        '2.68814814814815');
    expect(n('1e12').toDecimal(), '1E12');
  });

  test('surds simplify', () {
    expect(exact(n('8').sqrt(budget)), '2√2');
    final root2 = n('2').sqrt(budget);
    expect(exact(root2.multiply(root2, budget)), '2');
    expect(exact(n('1').divide(n('1').add(root2), budget)), '-1+√2');
    final tiny = Value.rational(
        Rational(BigInt.from(490), BigInt.from(10).pow(16)));
    expect(exact(tiny.sqrt(budget)), '7√10/100000000');
  });

  test('nested radical falls back to floating point', () {
    final two = n('2');
    var nested = two.sqrt(budget);
    for (var i = 0; i < 3; i++) {
      nested = two.add(nested).sqrt(budget);
    }
    final half = two.sqrt(budget).divide(two, budget);
    final result = half.add(nested);
    expect(result, isA<ApproxValue>());
    expect(result.toDecimal(), '2.697476235');
  });

  test('too many terms falls back', () {
    var sum = n('0');
    for (final p in [2, 3, 5, 7, 11, 13, 17, 19, 23]) {
      sum = sum.add(n('$p').sqrt(budget));
    }
    expect(sum, isA<ApproxValue>());
  });

  test('huge powers stay bounded', () {
    expect(n('2').powInt(100, budget).toDecimal(), '1.2676506E30');
    expect(() => n('10').powInt(1000000, budget),
        throwsKind(MathErrorKind.overflow));
  });

  test('errors', () {
    expect(() => n('1').divide(n('0'), budget),
        throwsKind(MathErrorKind.divisionByZero));
    expect(() => n('-1').sqrt(budget), throwsKind(MathErrorKind.domain));
    expect(() => n('.'), throwsKind(MathErrorKind.syntax));
  });

  test('timeout, step limit and cancellation', () {
    expect(EvalBudget(timeout: Duration.zero).tick,
        throwsKind(MathErrorKind.timeout));
    expect(() => n('999999999999989').sqrt(EvalBudget(maxSteps: 100)),
        throwsKind(MathErrorKind.timeout));
    final token = CancelToken()..cancel();
    expect(EvalBudget(token: token).tick,
        throwsKind(MathErrorKind.cancelled));
  });
}

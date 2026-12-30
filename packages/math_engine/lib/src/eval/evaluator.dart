import 'dart:math' as math;

import '../errors.dart';
import '../limits.dart';
import '../number/rational.dart';
import '../number/surd.dart';
import '../number/value.dart';
import '../parser/ast.dart';

enum AngleUnit { degree, radian, gradian }

/// Settings and memory that persist between calculations.
class Session {
  Session({this.angleUnit = AngleUnit.degree, this.percentOfLeft = true});

  AngleUnit angleUnit;

  /// true: 100+20% = 120. false: 100+20% = 100.2.
  bool percentOfLeft;
  final Map<String, Value> variables = {};
  Value ans = Value.rational(Rational.zero);
  Value preAns = Value.rational(Rational.zero);

  void commit(Value result) {
    preAns = ans;
    ans = result;
  }
}

class Evaluator {
  Evaluator(this.session, [EvalBudget? budget])
      : budget = budget ?? EvalBudget();

  final Session session;
  final EvalBudget budget;
  final Map<String, Value> _locals = {};

  static const _maxTerms = 10000;

  Value evaluate(Expr e) {
    budget.tick();
    return switch (e) {
      Num(:final value) => Value.rational(value),
      Name(:final name) => _name(name),
      Apply(:final op, :final args) => _apply(op, args),
    };
  }

  Value _name(String n) => switch (n) {
        'π' => ExactValue(Surd.pi),
        'ℯ' => Value.approx(math.e),
        'Ans' => session.ans,
        'PreAns' => session.preAns,
        _ => _locals[n] ?? session.variables[n] ?? _int(0),
      };

  Never _domain(String message) =>
      throw MathError(MathErrorKind.domain, message);

  Value _int(int n) => Value.rational(Rational.fromInt(n));

  Rational? _q(Value v) => v is ExactValue ? v.surd.asRational : null;

  BigInt _integer(Value v) {
    final q = _q(v);
    if (q != null && q.isInteger) return q.numerator;
    final d = v.toDouble();
    if (q == null && d == d.roundToDouble() && d.abs() < 1e15) {
      return BigInt.from(d);
    }
    _domain('A whole number is required');
  }

  Value _whole(BigInt n) => Value.rational(Rational(n));

  Value _apply(String op, List<Expr> args) {
    const unary = {
      'neg', 'fact', 'percent', 'sin', 'cos', 'tan', 'cot', 'asin', 'acos',
      'atan', 'acot', 'sinh', 'cosh', 'tanh', 'asinh', 'acosh', 'atanh',
      'ln', 'exp', 'sqrt', 'cbrt', 'abs', 'floor', 'ceil',
    };
    const ternary = {'sum', 'product', 'integral'};
    final count = unary.contains(op) ? 1 : (ternary.contains(op) ? 3 : 2);
    if (args.length != count && !(op == 'log' && args.length == 1)) {
      throw MathError(MathErrorKind.syntax, '$op needs $count value(s)');
    }
    if (op == 'sum' || op == 'product') return _series(op == 'sum', args);
    if (op == 'integral') return _integral(args);
    if (op == 'deriv') return _derivative(args);

    final a = evaluate(args[0]);
    final percent = args.length == 2 &&
        args[1] is Apply &&
        (args[1] as Apply).op == 'percent';
    if (session.percentOfLeft && percent && (op == 'add' || op == 'sub')) {
      final share = a.multiply(evaluate(args[1]), budget);
      return op == 'add' ? a.add(share) : a.subtract(share);
    }
    final b = args.length == 2 ? evaluate(args[1]) : null;
    final x = a.toDouble();

    return switch (op) {
      'neg' => a.negate(),
      'add' => a.add(b!),
      'sub' => a.subtract(b!),
      'mul' => a.multiply(b!, budget),
      'div' => a.divide(b!, budget),
      'pow' => _power(a, b!),
      'mod' => a.subtract(b!.multiply(_floor(a.divide(b, budget)), budget)),
      'percent' => a.divide(_int(100), budget),
      'fact' => _factorial(_integer(a)),
      'npr' => _choose(_integer(a), _integer(b!), ordered: true),
      'ncr' => _choose(_integer(a), _integer(b!), ordered: false),
      'gcd' => _whole(_integer(a).gcd(_integer(b!))),
      'lcm' => _lcm(_integer(a), _integer(b!)),
      'sqrt' => a.sqrt(budget),
      'cbrt' => _root(3, a),
      'root' => _root(_integer(a).toInt(), b!),
      'abs' => x < 0 ? a.negate() : a,
      'floor' => _floor(a),
      'ceil' => _floor(a.negate()).negate(),
      'ln' => x > 0 ? Value.approx(math.log(x)) : _domain('ln needs x > 0'),
      'log' => b == null ? _log(_int(10), a) : _log(a, b),
      'exp' => Value.approx(math.exp(x)),
      'sin' || 'cos' || 'tan' || 'cot' => _trig(op, a),
      'asin' || 'acos' || 'atan' || 'acot' => _inverse(op, a),
      'sinh' => Value.approx((math.exp(x) - math.exp(-x)) / 2),
      'cosh' => Value.approx((math.exp(x) + math.exp(-x)) / 2),
      'tanh' => Value.approx(1 - 2 / (math.exp(2 * x) + 1)),
      'asinh' => Value.approx(
          x.sign * math.log(x.abs() + math.sqrt(x * x + 1))),
      'acosh' => x >= 1
          ? Value.approx(math.log(x + math.sqrt(x * x - 1)))
          : _domain('acosh needs x ≥ 1'),
      'atanh' => x.abs() < 1
          ? Value.approx(math.log((1 + x) / (1 - x)) / 2)
          : _domain('atanh needs |x| < 1'),
      _ => throw MathError(MathErrorKind.syntax, 'Unknown function $op'),
    };
  }

  Value _floor(Value v) {
    final q = _q(v);
    if (q == null) return Value.approx(v.toDouble().floorToDouble());
    var n = q.numerator ~/ q.denominator;
    if (q.isNegative && !q.isInteger) n -= BigInt.one;
    return _whole(n);
  }

  Value _factorial(BigInt n) {
    if (n.isNegative) _domain('Factorial needs n ≥ 0');
    if (n > BigInt.from(1000)) {
      throw const MathError(MathErrorKind.overflow, 'Factorial is too large');
    }
    var out = BigInt.one;
    for (var i = 2; i <= n.toInt(); i++) {
      budget.tick();
      out *= BigInt.from(i);
    }
    return _whole(out);
  }

  Value _choose(BigInt n, BigInt r, {required bool ordered}) {
    if (r.isNegative || n < r) _domain('Need 0 ≤ r ≤ n');
    var k = r;
    if (!ordered && n - r < k) k = n - r;
    var out = BigInt.one;
    for (var i = BigInt.one; i <= k; i += BigInt.one) {
      budget.tick();
      out = ordered ? out * (n - i + BigInt.one) : out * (n - k + i) ~/ i;
      if (out.bitLength > Rational.maxBits) {
        throw const MathError(MathErrorKind.overflow, 'Result is too large');
      }
    }
    return _whole(out);
  }

  Value _lcm(BigInt a, BigInt b) => a == BigInt.zero || b == BigInt.zero
      ? _int(0)
      : _whole((a ~/ a.gcd(b) * b).abs());

  Value _power(Value base, Value exponent) {
    final e = _q(exponent);
    if (e != null && e.numerator.abs() <= BigInt.from(1000000)) {
      if (e.isInteger) return base.powInt(e.numerator.toInt(), budget);
      if (e.denominator <= BigInt.from(100)) {
        return _root(e.denominator.toInt(), base)
            .powInt(e.numerator.toInt(), budget);
      }
    }
    return Value.approx(
        math.pow(base.toDouble(), exponent.toDouble()).toDouble());
  }

  Value _root(int n, Value a) {
    if (n < 1 || n > 100) _domain('Root index must be 1 to 100');
    if (n == 2) return a.sqrt(budget);
    final x = a.toDouble();
    if (x < 0 && n.isEven) _domain('Even root of a negative number');
    final guess = x.sign * math.pow(x.abs(), 1 / n);
    final q = _q(a);
    if (q != null) {
      BigInt? exact(BigInt m) {
        final r = BigInt.from(math.pow(m.abs().toDouble(), 1 / n).round());
        if (r.pow(n) != m.abs()) return null;
        return m.isNegative ? -r : r;
      }

      if (q.numerator.bitLength < 900 && q.denominator.bitLength < 900) {
        final top = exact(q.numerator);
        final bottom = exact(q.denominator);
        if (top != null && bottom != null) {
          return Value.rational(Rational(top, bottom));
        }
      }
    }
    return Value.approx(guess.toDouble());
  }

  Value _log(Value base, Value a) {
    final b = base.toDouble();
    final x = a.toDouble();
    if (b <= 0 || b == 1 || x <= 0) _domain('Invalid logarithm');
    final result = math.log(x) / math.log(b);
    final whole = result.round();
    final bq = _q(base);
    if (bq != null && bq.tryPow(whole) == _q(a) && _q(a) != null) {
      return _int(whole);
    }
    return Value.approx(result);
  }

  double get _halfTurn => switch (session.angleUnit) {
        AngleUnit.degree => 180,
        AngleUnit.radian => math.pi,
        AngleUnit.gradian => 200,
      };

  /// sin of a multiple of 15 degrees, as an exact surd.
  Surd _sine(int degrees) {
    var d = degrees % 360;
    if (d >= 180) return -_sine(d - 180);
    if (d > 90) d = 180 - d;
    Surd root(int n, int m) =>
        Surd.sqrtRational(Rational.fromInt(n, m), budget)!;
    return switch (d) {
      0 => Surd.rational(Rational.zero),
      15 => root(6, 16).add(-root(2, 16))!,
      30 => Surd.rational(Rational.fromInt(1, 2)),
      45 => root(1, 2),
      60 => root(3, 4),
      75 => root(6, 16).add(root(2, 16))!,
      _ => Surd.rational(Rational.one),
    };
  }

  Value _exactTrig(String op, int degrees) {
    final s = ExactValue(_sine(degrees));
    final c = ExactValue(_sine(degrees + 90));
    if (op == 'sin') return s;
    if (op == 'cos') return c;
    final top = op == 'tan' ? s : c;
    final bottom = op == 'tan' ? c : s;
    if (bottom.isZero) _domain('$op is undefined here');
    return top.divide(bottom, budget);
  }

  Rational? _exactDegrees(Value v) {
    final q = _q(v);
    switch (session.angleUnit) {
      case AngleUnit.degree:
        return q;
      case AngleUnit.gradian:
        return q == null ? null : q * Rational.fromInt(9, 10);
      case AngleUnit.radian:
        if (v.isZero) return Rational.zero;
        if (v is! ExactValue || v.surd.terms.length != 1) return null;
        final c = v.surd.terms[(1, 1)];
        return c == null ? null : c * Rational.fromInt(180);
    }
  }

  Value _trig(String op, Value a) {
    final d = _exactDegrees(a);
    if (d != null && d.isInteger && d.numerator % BigInt.from(15) == BigInt.zero) {
      return _exactTrig(op, (d.numerator % BigInt.from(360)).toInt());
    }
    final r = a.toDouble() * (math.pi / _halfTurn);
    return Value.approx(switch (op) {
      'sin' => math.sin(r),
      'cos' => math.cos(r),
      'tan' => math.tan(r),
      _ => math.cos(r) / math.sin(r),
    });
  }

  Value _fromDegrees(int d) => switch (session.angleUnit) {
        AngleUnit.degree => _int(d),
        AngleUnit.gradian => Value.rational(Rational.fromInt(d * 10, 9)),
        AngleUnit.radian => ExactValue(Surd.pi)
            .multiply(Value.rational(Rational.fromInt(d, 180)), budget),
      };

  Value _inverse(String op, Value a) {
    final x = a.toDouble();
    if ((op == 'asin' || op == 'acos') && x.abs() > 1) {
      _domain('$op needs −1 ≤ x ≤ 1');
    }
    if (a is ExactValue) {
      final forward = op.substring(1);
      final from = op == 'acos' ? 0 : -90;
      for (var d = from; d <= from + 180; d += 15) {
        if (forward == 'tan' && d.abs() == 90) continue;
        if (forward == 'cot' && d == 0) continue;
        final v = _exactTrig(forward, d) as ExactValue;
        if (v.surd.toText() == a.surd.toText()) return _fromDegrees(d);
      }
    }
    final r = switch (op) {
      'asin' => math.asin(x),
      'acos' => math.acos(x),
      'atan' => math.atan(x),
      _ => x == 0 ? math.pi / 2 : math.atan(1 / x),
    };
    return Value.approx(r * (_halfTurn / math.pi));
  }

  /// Runs [body] with x bound, restoring any outer binding afterwards.
  T _bind<T>(Value x, T Function() body) {
    final outer = _locals['x'];
    _locals['x'] = x;
    try {
      return body();
    } finally {
      if (outer == null) {
        _locals.remove('x');
      } else {
        _locals['x'] = outer;
      }
    }
  }

  Value _series(bool isSum, List<Expr> args) {
    final from = _integer(evaluate(args[1]));
    final to = _integer(evaluate(args[2]));
    if (to - from >= BigInt.from(_maxTerms)) _domain('Too many terms');
    var total = _int(isSum ? 0 : 1);
    for (var i = from; i <= to; i += BigInt.one) {
      final term = _bind(_whole(i), () => evaluate(args[0]));
      total = isSum ? total.add(term) : total.multiply(term, budget);
    }
    return total;
  }

  double _at(Expr f, double x) =>
      _bind(Value.approx(x), () => evaluate(f).toDouble());

  /// Adaptive Simpson over ten starting panels.
  Value _integral(List<Expr> args) {
    final lo = evaluate(args[1]).toDouble();
    final hi = evaluate(args[2]).toDouble();
    final f = args[0];
    double simpson(double a, double fa, double fm, double b, double fb) =>
        (b - a) / 6 * (fa + 4 * fm + fb);

    double refine(double a, double fa, double m, double fm, double b,
        double fb, int depth) {
      final l = (a + m) / 2;
      final r = (m + b) / 2;
      final fl = _at(f, l);
      final fr = _at(f, r);
      final whole = simpson(a, fa, fm, b, fb);
      final halves =
          simpson(a, fa, fl, m, fm) + simpson(m, fm, fr, b, fb);
      final error = halves - whole;
      if (error.abs() <= 1e-11 * math.max(1, halves.abs())) {
        return halves + error / 15;
      }
      if (depth == 0) _domain('The integral does not converge');
      return refine(a, fa, l, fl, m, fm, depth - 1) +
          refine(m, fm, r, fr, b, fb, depth - 1);
    }

    final step = (hi - lo) / 10;
    var total = 0.0;
    for (var i = 0; i < 10; i++) {
      final a = lo + i * step;
      final b = a + step;
      final m = (a + b) / 2;
      total += refine(a, _at(f, a), m, _at(f, m), b, _at(f, b), 30);
    }
    return Value.approx(total);
  }

  /// Five-point central difference.
  Value _derivative(List<Expr> args) {
    final x = evaluate(args[1]).toDouble();
    final h = 1e-3 * math.max(1, x.abs());
    double f(double k) => _at(args[0], x + k * h);
    return Value.approx((f(-2) - 8 * f(-1) + 8 * f(1) - f(2)) / (12 * h));
  }
}

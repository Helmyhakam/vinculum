import 'dart:math' as math;

import '../errors.dart';
import '../limits.dart';
import 'format.dart';
import 'rational.dart';
import 'surd.dart';

/// A real number that stays exact while that is affordable.
sealed class Value {
  const Value();

  static Value rational(Rational r) => r.isOversized
      ? Value.approx(r.toDouble())
      : ExactValue(Surd.rational(r));

  static Value approx(double v) {
    if (v.isNaN) {
      throw const MathError(MathErrorKind.domain, 'Undefined result');
    }
    if (v.isInfinite) {
      throw const MathError(MathErrorKind.overflow, 'Result is too large');
    }
    return ApproxValue(v);
  }

  static Value parse(String text) => Value.rational(Rational.parse(text));

  double toDouble();
  bool get isZero;

  String toDecimal({int digits = 10});

  Value negate() => switch (this) {
        ExactValue(:final surd) => ExactValue(-surd),
        ApproxValue(:final value) => Value.approx(-value),
      };

  Value add(Value other) =>
      _exact(other, (a, b) => a.add(b)) ??
      Value.approx(toDouble() + other.toDouble());

  Value subtract(Value other) => add(other.negate());

  Value multiply(Value other, EvalBudget budget) =>
      _exact(other, (a, b) => a.multiply(b, budget)) ??
      Value.approx(toDouble() * other.toDouble());

  Value divide(Value other, EvalBudget budget) {
    if (other.isZero) {
      throw const MathError(MathErrorKind.divisionByZero, 'Division by zero');
    }
    return _exact(other, (a, b) {
          final inverse = b.reciprocal(budget);
          return inverse == null ? null : a.multiply(inverse, budget);
        }) ??
        Value.approx(toDouble() / other.toDouble());
  }

  Value sqrt(EvalBudget budget) {
    budget.tick();
    final self = this;
    if (self is ExactValue) {
      final q = self.surd.asRational;
      if (q != null) {
        final root = Surd.sqrtRational(q, budget);
        if (root != null) return ExactValue(root);
      }
    }
    return Value.approx(math.sqrt(toDouble()));
  }

  Value powInt(int exponent, EvalBudget budget) {
    budget.tick();
    if (isZero && exponent <= 0) {
      throw const MathError(MathErrorKind.domain, '0 to this power is undefined');
    }
    final self = this;
    if (self is ExactValue) {
      final result = self.surd.asRational?.tryPow(exponent);
      if (result != null) return Value.rational(result);
    }
    return Value.approx(math.pow(toDouble(), exponent).toDouble());
  }

  Value? _exact(Value other, Surd? Function(Surd, Surd) op) {
    final a = this;
    if (a is! ExactValue || other is! ExactValue) return null;
    final result = op(a.surd, other.surd);
    return result == null ? null : ExactValue(result);
  }
}

final class ExactValue extends Value {
  const ExactValue(this.surd);

  final Surd surd;

  @override
  double toDouble() => surd.toDouble();

  @override
  bool get isZero => surd.isZero;

  @override
  String toDecimal({int digits = 10}) {
    final q = surd.asRational;
    return q != null
        ? formatRational(q, digits: digits)
        : formatDouble(toDouble(), digits: digits);
  }
}

final class ApproxValue extends Value {
  const ApproxValue(this.value);

  final double value;

  @override
  double toDouble() => value;

  @override
  bool get isZero => value == 0;

  @override
  String toDecimal({int digits = 10}) => formatDouble(value, digits: digits);
}

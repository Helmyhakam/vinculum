import 'dart:math' as math;

import '../errors.dart';
import '../limits.dart';
import 'rational.dart';

/// Square-free radicand and power of π.
typedef SurdKey = (int radicand, int piPower);

/// An exact sum of terms `c·√r·π^k`. Operations return null once a result
/// passes the complexity caps, so the caller can fall back to floating point.
class Surd {
  Surd._(this.terms);

  factory Surd.rational(Rational r) =>
      Surd._(r.isZero ? const {} : {(1, 0): r});

  static final pi = Surd._({(1, 1): Rational.one});

  static const maxTerms = 8;
  static const maxRadicand = 1000000000000000; // 1e15
  static const maxPiPower = 4;

  final Map<SurdKey, Rational> terms;

  bool get isZero => terms.isEmpty;

  Rational? get asRational {
    if (terms.isEmpty) return Rational.zero;
    return terms.length == 1 ? terms[(1, 0)] : null;
  }

  static Surd? _checked(Map<SurdKey, Rational> map) {
    map.removeWhere((_, c) => c.isZero);
    if (map.length > maxTerms) return null;
    for (final entry in map.entries) {
      if (entry.value.isOversized || entry.key.$2.abs() > maxPiPower) {
        return null;
      }
    }
    return Surd._(map);
  }

  Surd operator -() => Surd._({
        for (final e in terms.entries) e.key: -e.value,
      });

  Surd? add(Surd other) {
    final out = Map.of(terms);
    other.terms.forEach((key, c) {
      out[key] = (out[key] ?? Rational.zero) + c;
    });
    return _checked(out);
  }

  Surd? multiply(Surd other, EvalBudget budget) {
    final out = <SurdKey, Rational>{};
    for (final a in terms.entries) {
      for (final b in other.terms.entries) {
        budget.tick();
        final g = a.key.$1.gcd(b.key.$1);
        final left = a.key.$1 ~/ g;
        final right = b.key.$1 ~/ g;
        if (left > maxRadicand ~/ right) return null;
        final key = (left * right, a.key.$2 + b.key.$2);
        out[key] = (out[key] ?? Rational.zero) +
            a.value * b.value * Rational.fromInt(g);
      }
    }
    return _checked(out);
  }

  /// Handles one term, or a two-term surd by multiplying by its conjugate.
  Surd? reciprocal(EvalBudget budget) {
    if (isZero) {
      throw const MathError(MathErrorKind.divisionByZero, 'Division by zero');
    }
    if (terms.length == 1) {
      final e = terms.entries.first;
      final (r, k) = e.key;
      return _checked({
        (r, -k): Rational.one / (e.value * Rational.fromInt(r)),
      });
    }
    if (terms.length != 2 || terms.keys.any((key) => key.$2 != 0)) {
      return null;
    }
    final last = terms.keys.last;
    final conjugate = Surd._({...terms, last: -terms[last]!});
    final norm = multiply(conjugate, budget)?.asRational;
    if (norm == null || norm.isZero) return null;
    return conjugate.multiply(Surd.rational(Rational.one / norm), budget);
  }

  /// Exact square root of a non-negative rational, or null if too large.
  static Surd? sqrtRational(Rational q, EvalBudget budget) {
    if (q.isNegative) {
      throw const MathError(
          MathErrorKind.domain, 'Square root of a negative number');
    }
    if (q.isZero) return Surd.rational(q);
    final limit = BigInt.from(maxRadicand);
    if (q.numerator > limit || q.denominator > limit) return null;
    final (a, r) = _splitSquare(q.numerator.toInt(), budget);
    final (b, s) = _splitSquare(q.denominator.toInt(), budget);
    if (r > maxRadicand ~/ s) return null;
    // a√r / (b√s) = a√(rs) / (bs)
    return _checked({
      (r * s, 0): Rational(BigInt.from(a), BigInt.from(b) * BigInt.from(s)),
    });
  }

  /// Splits m into (outside, inside) so that m = outside² · inside.
  static (int, int) _splitSquare(int m, EvalBudget budget) {
    var rest = m;
    var outside = 1;
    var inside = 1;
    for (var p = 2; p * p * p <= rest; p++) {
      budget.tick();
      var count = 0;
      while (rest % p == 0) {
        rest ~/= p;
        count++;
      }
      for (var i = 0; i < count ~/ 2; i++) {
        outside *= p;
      }
      if (count.isOdd) inside *= p;
    }
    // What is left has at most two prime factors.
    final root = math.sqrt(rest).round();
    if (root * root == rest) {
      outside *= root;
    } else {
      inside *= rest;
    }
    return (outside, inside);
  }

  double toDouble() {
    var sum = 0.0;
    terms.forEach((key, c) {
      sum += c.toDouble() * math.sqrt(key.$1) * math.pow(math.pi, key.$2);
    });
    return sum;
  }

  /// Plain-text exact form, for example `7√10/100000000`.
  String toText() {
    if (isZero) return '0';
    final keys = terms.keys.toList()
      ..sort((a, b) => a.$2 != b.$2 ? a.$2 - b.$2 : a.$1 - b.$1);
    final out = StringBuffer();
    for (final key in keys) {
      final c = terms[key]!;
      final (r, k) = key;
      if (c.isNegative) {
        out.write('-');
      } else if (out.isNotEmpty) {
        out.write('+');
      }
      final a = c.numerator.abs();
      final piText = k.abs() > 1 ? 'π^${k.abs()}' : 'π';
      final symbols = '${k > 0 ? piText : ''}${r > 1 ? '√$r' : ''}';
      out.write(a == BigInt.one && symbols.isNotEmpty ? symbols : '$a$symbols');
      final below = [
        if (c.denominator > BigInt.one) '${c.denominator}',
        if (k < 0) piText,
      ];
      if (below.length == 1) out.write('/${below.first}');
      if (below.length > 1) out.write('/(${below.join()})');
    }
    return out.toString();
  }
}

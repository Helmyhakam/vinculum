import '../errors.dart';

/// An exact fraction in lowest terms with a positive denominator.
class Rational implements Comparable<Rational> {
  factory Rational(BigInt numerator, [BigInt? denominator]) {
    var n = numerator;
    var d = denominator ?? BigInt.one;
    if (d == BigInt.zero) {
      throw const MathError(MathErrorKind.divisionByZero, 'Division by zero');
    }
    if (d.isNegative) {
      n = -n;
      d = -d;
    }
    final g = n.gcd(d);
    return Rational._(n ~/ g, d ~/ g);
  }

  Rational._(this.numerator, this.denominator);

  factory Rational.fromInt(int n, [int d = 1]) =>
      Rational(BigInt.from(n), BigInt.from(d));

  /// Parses `12`, `0.1`, `.5` or `-1.5e-3` without any rounding.
  factory Rational.parse(String text) {
    final m = _pattern.firstMatch(text);
    if (m == null || '${m[2]}${m[3] ?? ''}'.isEmpty) {
      throw MathError(MathErrorKind.syntax, 'Not a number: $text');
    }
    final whole = m[2]!;
    final fraction = m[3] ?? '';
    final exponent = int.tryParse(m[4] ?? '0');
    if (exponent == null ||
        exponent.abs() > 2000 ||
        whole.length + fraction.length > 2000) {
      throw const MathError(MathErrorKind.overflow, 'Number is too large');
    }
    var n = BigInt.parse('$whole$fraction');
    if (m[1] == '-') n = -n;
    final shift = exponent - fraction.length;
    final scale = BigInt.from(10).pow(shift.abs());
    return shift >= 0 ? Rational(n * scale) : Rational(n, scale);
  }

  static final _pattern =
      RegExp(r'^(-?)(\d*)(?:\.(\d*))?(?:[eE]([+-]?\d+))?$');

  /// Above this size, callers switch to floating point.
  static const maxBits = 8192;

  static final zero = Rational.fromInt(0);
  static final one = Rational.fromInt(1);

  final BigInt numerator;
  final BigInt denominator;

  bool get isZero => numerator == BigInt.zero;
  bool get isNegative => numerator.isNegative;
  bool get isInteger => denominator == BigInt.one;
  bool get isOversized =>
      numerator.bitLength + denominator.bitLength > maxBits;

  Rational operator +(Rational o) => Rational(
      numerator * o.denominator + o.numerator * denominator,
      denominator * o.denominator);
  Rational operator -(Rational o) => this + -o;
  Rational operator *(Rational o) =>
      Rational(numerator * o.numerator, denominator * o.denominator);
  Rational operator /(Rational o) =>
      Rational(numerator * o.denominator, denominator * o.numerator);
  Rational operator -() => Rational._(-numerator, denominator);

  /// Returns null when the exact result would exceed [maxBits].
  Rational? tryPow(int exponent) {
    final size = numerator.bitLength + denominator.bitLength;
    if (exponent.abs() > maxBits || size * exponent.abs() > maxBits * 2) {
      return null;
    }
    final e = exponent.abs();
    final result = Rational._(numerator.pow(e), denominator.pow(e));
    return exponent < 0 ? one / result : result;
  }

  double toDouble() {
    var n = numerator;
    var d = denominator;
    final bits = n.bitLength > d.bitLength ? n.bitLength : d.bitLength;
    if (bits > 1000) {
      n = n >> (bits - 1000);
      d = d >> (bits - 1000);
    }
    return n.toDouble() / d.toDouble();
  }

  @override
  int compareTo(Rational o) =>
      (numerator * o.denominator).compareTo(o.numerator * denominator);

  @override
  bool operator ==(Object other) =>
      other is Rational &&
      numerator == other.numerator &&
      denominator == other.denominator;

  @override
  int get hashCode => Object.hash(numerator, denominator);

  @override
  String toString() => isInteger ? '$numerator' : '$numerator/$denominator';
}

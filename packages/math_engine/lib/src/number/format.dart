import '../errors.dart';
import 'rational.dart';

/// Rounds half-up to [digits] significant figures using integer arithmetic.
String formatRational(Rational r, {int digits = 10}) {
  if (r.isZero) return '0';
  final n = r.numerator.abs();
  final d = r.denominator;
  final ten = BigInt.from(10);

  var e = n.toString().length - d.toString().length;
  final below = e >= 0 ? n < d * ten.pow(e) : n * ten.pow(-e) < d;
  if (below) e--;

  final shift = digits - 1 - e;
  final top = shift >= 0 ? n * ten.pow(shift) : n;
  final bottom = shift >= 0 ? d : d * ten.pow(-shift);
  var q = (top * BigInt.two + bottom) ~/ (bottom * BigInt.two);
  if (q >= ten.pow(digits)) {
    q = q ~/ ten;
    e++;
  }

  final s = q.toString();
  final sign = r.isNegative ? '-' : '';
  if (e < -9 || e >= digits) {
    return '$sign${_trim(s[0], s.substring(1))}E$e';
  }
  if (e >= 0) {
    return '$sign${_trim(s.substring(0, e + 1), s.substring(e + 1))}';
  }
  return '$sign${_trim('0', '${'0' * (-e - 1)}$s')}';
}

/// Formats a double, hiding binary noise such as 0.30000000000000004.
String formatDouble(double v, {int digits = 10}) {
  if (!v.isFinite) {
    throw const MathError(MathErrorKind.overflow, 'Result is not finite');
  }
  if (v == 0) return '0';
  return formatRational(Rational.parse(v.toStringAsExponential(14)),
      digits: digits);
}

String _trim(String whole, String fraction) {
  final f = fraction.replaceFirst(RegExp(r'0+$'), '');
  return f.isEmpty ? whole : '$whole.$f';
}

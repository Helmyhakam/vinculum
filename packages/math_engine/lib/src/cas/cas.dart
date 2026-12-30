import 'dart:math' as math;

import '../errors.dart';
import '../eval/evaluator.dart';
import '../limits.dart';
import '../number/rational.dart';
import '../parser/ast.dart';

/// coefficient × product of atoms raised to integer powers.
typedef _Term = (Rational, Map<String, int>);
typedef _Poly = Map<String, _Term>;

Expr _n(int v) => Num(Rational.fromInt(v));
Expr _add(Expr a, Expr b) => Apply('add', [a, b]);
Expr _sub(Expr a, Expr b) => Apply('sub', [a, b]);
Expr _mul(Expr a, Expr b) => Apply('mul', [a, b]);
Expr _div(Expr a, Expr b) => Apply('div', [a, b]);
Expr _pow(Expr a, Expr b) => Apply('pow', [a, b]);
Expr _fn(String f, Expr a) => Apply(f, [a]);

class Cas {
  Cas({this.angleUnit = AngleUnit.radian, EvalBudget? budget})
      : budget = budget ?? EvalBudget();

  final AngleUnit angleUnit;
  final EvalBudget budget;
  final Map<String, Expr> _atoms = {};

  static const _maxTerms = 500;
  static const _maxPower = 50;

  Expr simplify(Expr e) => _build(_norm(e, false));
  Expr expand(Expr e) => _build(_norm(e, true));

  Never _fail(String message) =>
      throw MathError(MathErrorKind.domain, message);

  // ---- Normal form ----

  void _put(_Poly out, Rational c, Map<String, int> powers) {
    budget.tick();
    final p = Map.of(powers);
    for (final key in p.keys.toList()) {
      final atom = _atoms[key];
      if (atom case Apply(op: 'sqrt', args: [Num(:final value)])) {
        while (p[key]! >= 2) {
          c *= value;
          p[key] = p[key]! - 2;
        }
      }
    }
    p.removeWhere((_, n) => n == 0);
    final id = (p.entries.map((e) => '${e.key}^${e.value}').toList()..sort())
        .join(' ');
    final sum = c + (out[id]?.$1 ?? Rational.zero);
    if (sum.isOversized) _fail('Numbers grew too large');
    if (sum.isZero) {
      out.remove(id);
    } else {
      out[id] = (sum, p);
    }
    if (out.length > _maxTerms) _fail('Expression is too large');
  }

  _Poly _const(Rational c) {
    final out = <String, _Term>{};
    _put(out, c, {});
    return out;
  }

  _Poly _atom(Expr e, [int power = 1]) {
    final key = e.toString();
    _atoms[key] = e;
    final out = <String, _Term>{};
    _put(out, Rational.one, {key: power});
    return out;
  }

  _Poly _sum(_Poly a, _Poly b, [bool negate = false]) {
    final out = Map.of(a);
    for (final (c, p) in b.values) {
      _put(out, negate ? -c : c, p);
    }
    return out;
  }

  _Poly _product(_Poly a, _Poly b) {
    final out = <String, _Term>{};
    for (final (c1, p1) in a.values) {
      for (final (c2, p2) in b.values) {
        final p = Map.of(p1);
        p2.forEach((k, n) => p[k] = (p[k] ?? 0) + n);
        _put(out, c1 * c2, p);
      }
    }
    return out;
  }

  _Poly _wrap(_Poly p) => p.length > 1 ? _atom(_build(p)) : p;

  _Poly _norm(Expr e, bool expand) {
    budget.tick();
    switch (e) {
      case Num(:final value):
        return _const(value);
      case Name():
        return _atom(e);
      case Apply(:final op, :final args):
        _Poly arg(int i) => _norm(args[i], expand);
        switch (op) {
          case 'add':
            return _sum(arg(0), arg(1));
          case 'sub':
            return _sum(arg(0), arg(1), true);
          case 'neg':
            return _sum({}, arg(0), true);
          case 'mul':
            var a = arg(0), b = arg(1);
            if (!expand && a.length > 1 && b.length > 1) {
              a = _wrap(a);
              b = _wrap(b);
            }
            return _product(a, b);
          case 'div':
            var a = arg(0);
            final b = arg(1);
            if (b.isEmpty) {
              throw const MathError(
                  MathErrorKind.divisionByZero, 'Division by zero');
            }
            if (b.length > 1 && !expand) a = _wrap(a);
            return _product(a, _power(b, -1, expand));
          case 'pow':
            final base = arg(0), exponent = arg(1);
            final q = exponent.isEmpty
                ? Rational.zero
                : (exponent.length == 1 ? exponent['']?.$1 : null);
            if (q != null &&
                q.isInteger &&
                q.numerator.abs() <= BigInt.from(_maxPower)) {
              return _power(base, q.numerator.toInt(), expand);
            }
            return _atom(_pow(_build(base), _build(exponent)));
          default:
            final built =
                Apply(op, [for (var i = 0; i < args.length; i++) _build(arg(i))]);
            const known = {
              '(ln 1)': 0, '(ln ℯ)': 1, '(sin 0)': 0,
              '(cos 0)': 1, '(exp 0)': 1, '(abs 0)': 0,
            };
            final value = known[built.toString()];
            return value == null
                ? _atom(built)
                : _const(Rational.fromInt(value));
        }
    }
  }

  _Poly _power(_Poly base, int n, bool expand) {
    if (base.isEmpty) {
      if (n <= 0) _fail('0 to this power is undefined');
      return {};
    }
    if (n == 0) return _const(Rational.one);
    if (base.length == 1) {
      final (c, p) = base.values.first;
      final raised = c.tryPow(n);
      if (raised == null) _fail('Numbers grew too large');
      final out = <String, _Term>{};
      _put(out, raised, {for (final e in p.entries) e.key: e.value * n});
      return out;
    }
    if (expand && n > 0) {
      var out = base;
      for (var i = 1; i < n; i++) {
        out = _product(out, base);
      }
      return out;
    }
    return _atom(_build(base), n);
  }

  Expr _build(_Poly poly) {
    int degree(_Term t) => t.$2.values.fold(0, (a, b) => a + b);
    final ids = poly.keys.toList()
      ..sort((a, b) {
        final d = degree(poly[b]!) - degree(poly[a]!);
        return d != 0 ? d : a.compareTo(b);
      });
    Expr? out;
    for (final id in ids) {
      final (c, p) = poly[id]!;
      Expr? top, bottom;
      Expr join(Expr? a, Expr b) => a == null ? b : _mul(a, b);
      if (c.numerator.abs() != BigInt.one) {
        top = Num(Rational(c.numerator.abs()));
      }
      if (c.denominator != BigInt.one) bottom = Num(Rational(c.denominator));
      for (final key in p.keys.toList()..sort()) {
        final n = p[key]!;
        final atom = _atoms[key]!;
        final factor = n.abs() == 1 ? atom : _pow(atom, _n(n.abs()));
        if (n > 0) {
          top = join(top, factor);
        } else {
          bottom = join(bottom, factor);
        }
      }
      var term = top ?? _n(1);
      if (bottom != null) term = _div(term, bottom);
      if (out == null) {
        out = c.isNegative ? _fn('neg', term) : term;
      } else {
        out = c.isNegative ? _sub(out, term) : _add(out, term);
      }
    }
    return out ?? _n(0);
  }

  // ---- Calculus ----

  bool _free(Expr e, String v) => switch (e) {
        Num() => true,
        Name(:final name) => name != v,
        Apply(:final args) => args.every((a) => _free(a, v)),
      };

  /// Radians per angle unit, as an exact expression.
  Expr get _k => switch (angleUnit) {
        AngleUnit.radian => _n(1),
        AngleUnit.degree => _div(const Name('π'), _n(180)),
        AngleUnit.gradian => _div(const Name('π'), _n(200)),
      };

  Expr differentiate(Expr e, [String v = 'x']) => simplify(_d(e, v));

  Expr _d(Expr e, String v) {
    budget.tick();
    if (_free(e, v)) return _n(0);
    if (e is Name) return _n(1);
    final Apply(:op, :args) = e as Apply;
    final u = args.first;
    Expr du() => _d(u, v);
    Expr chain(Expr outer) => _mul(outer, du());
    Expr square(Expr a) => _pow(a, _n(2));
    Expr root(Expr a) => _fn('sqrt', a);
    switch (op) {
      case 'add':
        return _add(du(), _d(args[1], v));
      case 'sub':
        return _sub(du(), _d(args[1], v));
      case 'neg':
        return _fn('neg', du());
      case 'mul':
        return _add(_mul(du(), args[1]), _mul(u, _d(args[1], v)));
      case 'div':
        final w = args[1];
        return _div(
            _sub(_mul(du(), w), _mul(u, _d(w, v))), square(w));
      case 'pow':
        final w = args[1];
        if (_free(w, v)) {
          return chain(_mul(w, _pow(u, _sub(w, _n(1)))));
        }
        if (_free(u, v)) return _mul(_mul(e, _fn('ln', u)), _d(w, v));
        return _mul(e,
            _add(_mul(_d(w, v), _fn('ln', u)), _div(_mul(w, du()), u)));
      case 'log':
        return args.length == 1
            ? _div(du(), _mul(u, _fn('ln', _n(10))))
            : _d(_div(_fn('ln', args[1]), _fn('ln', u)), v);
    }
    if (args.length != 1) _fail('Cannot differentiate $op');
    return chain(switch (op) {
      'sqrt' => _div(_n(1), _mul(_n(2), e)),
      'cbrt' => _div(_n(1), _mul(_n(3), square(e))),
      'ln' => _div(_n(1), u),
      'exp' => e,
      'abs' => _div(u, e),
      'sin' => _mul(_k, _fn('cos', u)),
      'cos' => _fn('neg', _mul(_k, _fn('sin', u))),
      'tan' => _div(_k, square(_fn('cos', u))),
      'cot' => _fn('neg', _div(_k, square(_fn('sin', u)))),
      'asin' => _div(_n(1), _mul(_k, root(_sub(_n(1), square(u))))),
      'acos' => _fn('neg', _div(_n(1), _mul(_k, root(_sub(_n(1), square(u)))))),
      'atan' => _div(_n(1), _mul(_k, _add(square(u), _n(1)))),
      'acot' => _fn('neg', _div(_n(1), _mul(_k, _add(square(u), _n(1))))),
      'sinh' => _fn('cosh', u),
      'cosh' => _fn('sinh', u),
      'tanh' => _div(_n(1), square(_fn('cosh', u))),
      'asinh' => _div(_n(1), root(_add(square(u), _n(1)))),
      'acosh' => _div(_n(1), root(_sub(square(u), _n(1)))),
      'atanh' => _div(_n(1), _sub(_n(1), square(u))),
      _ => _fail('Cannot differentiate $op'),
    });
  }

  /// Antiderivative without the constant of integration.
  Expr integrate(Expr e, [String v = 'x']) =>
      simplify(_integral(_norm(e, false), v, 0));

  Expr _integral(_Poly poly, String v, int depth) {
    if (depth > 8) _fail('No supported antiderivative');
    Expr total = _n(0);
    for (final entry in poly.entries) {
      final (c, p) = entry.value;
      var part = _integrateTerm(c, p, v, depth);
      if (part == null) {
        final term = _build({entry.key: entry.value});
        final expanded = _norm(term, true);
        if (_build(expanded).toString() == term.toString()) {
          _fail('No supported antiderivative');
        }
        part = _integral(expanded, v, depth + 1);
      }
      total = _add(total, part);
    }
    return total;
  }

  Expr? _integrateTerm(
      Rational c, Map<String, int> powers, String v, int depth) {
    final outside = <String, int>{};
    final inside = <(Expr, int)>[];
    powers.forEach((key, n) {
      final atom = _atoms[key]!;
      if (_free(atom, v)) {
        outside[key] = n;
      } else {
        inside.add((atom, n));
      }
    });
    final constant = <String, _Term>{};
    _put(constant, c, outside);
    final k = _build(constant);
    if (inside.isEmpty) return _mul(k, Name(v));

    for (var i = 0; i < inside.length; i++) {
      final (atom, n) = inside[i];
      Expr rest = _n(1);
      for (var j = 0; j < inside.length; j++) {
        if (j != i) {
          rest = _mul(rest, _pow(inside[j].$1, _n(inside[j].$2)));
        }
      }
      for (final (g, primitive) in _forms(atom, n, v)) {
        final dg = differentiate(g, v);
        if (dg case Num(value: final z) when z.isZero) continue;
        final ratio = simplify(_div(rest, dg));
        if (_free(ratio, v)) return _mul(_mul(k, ratio), primitive);
      }
    }
    return _byParts(k, inside, v, depth);
  }

  /// Candidate substitutions u = g, each with its antiderivative in u.
  List<(Expr, Expr)> _forms(Expr atom, int n, String v) {
    final power = n == -1
        ? _fn('ln', _fn('abs', atom))
        : _div(_pow(atom, _n(n + 1)), _n(n + 1));
    final out = [(atom, power)];
    if (atom case Apply(op: 'sqrt', args: [final u]) when n.abs() == 1) {
      out.add((
        u,
        n == 1 ? _div(_mul(_n(2), _mul(u, atom)), _n(3)) : _mul(_n(2), atom)
      ));
    }
    if (n == 1) {
      if (atom case Apply(op: 'pow', args: [final a, final u])
          when _free(a, v)) {
        out.add((u, _div(atom, _fn('ln', a))));
      }
      if (atom case Apply(:final op, args: [final u])) {
        final f = switch (op) {
          'sin' => _div(_fn('neg', _fn('cos', u)), _k),
          'cos' => _div(_fn('sin', u), _k),
          'tan' => _div(_fn('neg', _fn('ln', _fn('abs', _fn('cos', u)))), _k),
          'sinh' => _fn('cosh', u),
          'cosh' => _fn('sinh', u),
          'exp' => atom,
          'ln' => _sub(_mul(u, atom), u),
          _ => null,
        };
        if (f != null) out.add((u, f));
      }
    }
    final onePlusSquare = simplify(_add(_pow(Name(v), _n(2)), _n(1)));
    if (n == -1 && atom.toString() == onePlusSquare.toString()) {
      out.add((Name(v), _mul(_k, _fn('atan', Name(v)))));
    }
    return out;
  }

  /// Tabular integration of xⁿ times sin, cos or an exponential.
  Expr? _byParts(Expr k, List<(Expr, int)> inside, String v, int depth) {
    if (inside.length != 2) return null;
    final i = inside.indexWhere((f) => f.$1 is Name);
    if (i < 0) return null;
    final (x, n) = inside[i];
    final (f, m) = inside[1 - i];
    final suitable = f is Apply &&
        const {'sin', 'cos', 'exp', 'sinh', 'cosh', 'pow'}.contains(f.op);
    if (!suitable || m != 1 || n < 1 || n > 6) return null;
    Expr poly = _pow(x, _n(n));
    Expr anti = f;
    Expr total = _n(0);
    for (var step = 0; step <= n; step++) {
      anti = simplify(_integral(_norm(anti, false), v, depth + 1));
      final piece = _mul(poly, anti);
      total = step.isEven ? _add(total, piece) : _sub(total, piece);
      poly = differentiate(poly, v);
    }
    return _mul(k, total);
  }

  // ---- Factoring ----

  /// Factors a one-variable polynomial into linear and quadratic factors
  /// over the rationals. Any remaining part is left unfactored.
  Expr factor(Expr e) {
    final poly = _norm(e, true);
    final names = {for (final t in poly.values) ...t.$2.keys};
    if (names.isEmpty) return _build(poly);
    final x = _atoms[names.first]!;
    if (names.length != 1 ||
        x is! Name ||
        poly.values.any((t) => t.$2.values.any((n) => n < 0 || n > 20))) {
      _fail('Factor needs a polynomial in one variable');
    }
    final coefficients = <int, Rational>{
      for (final (c, p) in poly.values) p[names.first] ?? 0: c,
    };
    final degree = coefficients.keys.reduce(math.max);
    var lcm = BigInt.one;
    for (final c in coefficients.values) {
      lcm = lcm ~/ lcm.gcd(c.denominator) * c.denominator;
    }
    // Integer coefficients, lowest degree first.
    var rest = List.generate(degree + 1, (i) {
      final c = coefficients[i] ?? Rational.zero;
      return c.numerator * (lcm ~/ c.denominator);
    });
    var content = rest.reduce((a, b) => a.gcd(b));
    if (rest.last.isNegative) content = -content;
    rest = [for (final c in rest) c ~/ content];

    final found = <List<BigInt>>[];
    bool take(List<BigInt> d) {
      final q = _divide(rest, d);
      if (q == null) return false;
      found.add(d);
      rest = q;
      return true;
    }

    while (rest.length > 1 && rest.first == BigInt.zero) {
      take([BigInt.zero, BigInt.one]);
    }
    for (final q in _divisors(rest.last)) {
      for (final p in _divisors(rest.first)) {
        for (final sign in [BigInt.one, -BigInt.one]) {
          while (rest.length > 2 && take([-p * sign, q])) {}
        }
      }
    }
    while (rest.length > 4 && _quadratic(rest, take)) {}
    if (rest.length > 1) found.add(rest);

    Expr asExpr(List<BigInt> f) => simplify([
          for (var i = 0; i < f.length; i++)
            _mul(Num(Rational(f[i])), _pow(x, _n(i)))
        ].reduce(_add));
    final counts = <String, (Expr, int)>{};
    for (final f in found) {
      final part = asExpr(f);
      final old = counts[part.toString()]?.$2 ?? 0;
      counts[part.toString()] = (part, old + 1);
    }
    var scale = Rational(content, lcm);
    if (found.isEmpty) scale *= Rational(rest.first);
    Expr? out = scale == Rational.one ? null : Num(scale);
    for (final (part, count) in counts.values) {
      final f = count == 1 ? part : _pow(part, _n(count));
      out = out == null ? f : _mul(out, f);
    }
    return out ?? _n(1);
  }

  /// Exact division of integer polynomials, or null if it does not divide.
  List<BigInt>? _divide(List<BigInt> a, List<BigInt> d) {
    budget.tick();
    if (a.length < d.length) return null;
    final r = List.of(a);
    final q = List.filled(a.length - d.length + 1, BigInt.zero);
    for (var i = q.length - 1; i >= 0; i--) {
      final top = r[i + d.length - 1];
      if (top % d.last != BigInt.zero) return null;
      q[i] = top ~/ d.last;
      for (var j = 0; j < d.length; j++) {
        r[i + j] -= q[i] * d[j];
      }
    }
    return r.every((c) => c == BigInt.zero) ? q : null;
  }

  List<BigInt> _divisors(BigInt value) {
    final v = value.abs();
    if (v == BigInt.zero || v > BigInt.from(1000000000)) return [];
    final n = v.toInt();
    return [
      for (var i = 1; i * i <= n; i++)
        if (n % i == 0) ...[
          BigInt.from(i),
          if (i != n ~/ i) BigInt.from(n ~/ i),
        ],
    ];
  }

  /// Kronecker search: a factor's values at 0, 1 and −1 divide the
  /// polynomial's values there.
  bool _quadratic(List<BigInt> p, bool Function(List<BigInt>) take) {
    BigInt at(int x) =>
        p.reversed.fold(BigInt.zero, (sum, c) => sum * BigInt.from(x) + c);
    final zero = _divisors(at(0));
    final one = _divisors(at(1));
    final minus = _divisors(at(-1));
    if (zero.length * one.length * minus.length > 20000) return false;
    List<BigInt> signed(List<BigInt> l) => [...l, for (final d in l) -d];
    for (final c in signed(zero)) {
      for (final s in signed(one)) {
        for (final t in signed(minus)) {
          budget.tick();
          if ((s + t).isOdd) continue;
          final a = (s + t) ~/ BigInt.two - c;
          final b = (s - t) ~/ BigInt.two;
          if (a > BigInt.zero && take([c, b, a])) return true;
        }
      }
    }
    return false;
  }
}

import '../number/rational.dart';

/// The semantic tree used for evaluation and algebra.
sealed class Expr {
  const Expr();
}

final class Num extends Expr {
  const Num(this.value);
  final Rational value;

  @override
  String toString() => '$value';
}

/// A constant (π, ℯ) or a variable.
final class Name extends Expr {
  const Name(this.name);
  final String name;

  @override
  String toString() => name;
}

/// An operator or function applied to arguments.
final class Apply extends Expr {
  const Apply(this.op, this.args);
  final String op;
  final List<Expr> args;

  @override
  String toString() => '($op ${args.join(' ')})';
}

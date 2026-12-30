enum MathErrorKind {
  syntax,
  domain,
  divisionByZero,
  overflow,
  timeout,
  cancelled,
}

class MathError implements Exception {
  const MathError(this.kind, this.message);

  final MathErrorKind kind;
  final String message;

  @override
  String toString() => 'MathError(${kind.name}): $message';
}

import 'errors.dart';

/// Cooperative cancellation. It only works inside one isolate; to stop work
/// running in another isolate, the caller must kill that isolate.
class CancelToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

/// Bounds one evaluation by step count, wall-clock time and cancellation.
class EvalBudget {
  EvalBudget({
    this.maxSteps = 200000,
    this.timeout = const Duration(seconds: 10),
    this.token,
  });

  final int maxSteps;
  final Duration timeout;
  final CancelToken? token;
  final Stopwatch _watch = Stopwatch()..start();
  int _steps = 0;

  void tick() {
    if (token?.isCancelled ?? false) {
      throw const MathError(MathErrorKind.cancelled, 'Cancelled');
    }
    if (++_steps > maxSteps) {
      throw const MathError(MathErrorKind.timeout, 'Step limit reached');
    }
    if (_watch.elapsed >= timeout) {
      throw const MathError(MathErrorKind.timeout, 'Time limit reached');
    }
  }
}

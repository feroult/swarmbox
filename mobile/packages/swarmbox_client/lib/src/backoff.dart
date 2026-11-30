import 'dart:math';

/// How long to wait before the next try (02 §the connection layer): 0.5 s, 1 s, 2 s, … up to 30 s, with jitter so a
/// box that comes back is not hit by every phone at once.
class Backoff {
  Backoff({
    this.base = const Duration(milliseconds: 500),
    this.max = const Duration(seconds: 30),
    this.jitter = 0.2,
    Random? random,
  }) : assert(jitter >= 0 && jitter < 1),
       _random = random ?? Random();

  final Duration base;
  final Duration max;

  /// The share of the delay that is random, either way (0.2: ±20 %).
  final double jitter;
  final Random _random;

  /// The wait before try [attempt] (0 is the first retry).
  Duration delay(int attempt) {
    final exp = base.inMicroseconds * pow(2, min(attempt, 30));
    final capped = min(exp.toDouble(), max.inMicroseconds.toDouble());
    final spread = capped * jitter * (_random.nextDouble() * 2 - 1);
    return Duration(microseconds: (capped + spread).round().clamp(0, max.inMicroseconds));
  }
}

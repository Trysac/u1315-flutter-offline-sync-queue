import 'dart:math';

import 'sync_error.dart';
import 'sync_limits.dart';

/// Configuration for exponential retry backoff.
class RetryPolicy {
  /// Creates a retry policy.
  ///
  /// [initialDelay] is the delay after the first failure. Each later delay is
  /// multiplied by [multiplier], capped at [maxDelay] and at [maxAttempts]
  /// total attempts.
  RetryPolicy({
    this.initialDelay = const Duration(seconds: 1),
    this.multiplier = 2,
    this.maxDelay = const Duration(minutes: 5),
    this.maxAttempts = 5,
  }) {
    if (initialDelay.isNegative || initialDelay.compareTo(const Duration(hours: 1)) > 0) {
      throw InvalidOperationError('initialDelay must be between zero and one hour');
    }
    if (multiplier < 1 || multiplier > 10) {
      throw InvalidOperationError('multiplier must be between 1 and 10');
    }
    if (maxDelay.compareTo(initialDelay) < 0 || maxDelay.compareTo(const Duration(days: 1)) > 0) {
      throw InvalidOperationError('maxDelay must be between initialDelay and one day');
    }
    if (maxAttempts < 1 || maxAttempts > maxRetryAttempts) {
      throw InvalidOperationError('maxAttempts must be between 1 and $maxRetryAttempts');
    }
  }

  /// Delay after the first failed attempt.
  final Duration initialDelay;

  /// Factor applied to each successive delay.
  final double multiplier;

  /// Upper bound for any computed delay.
  final Duration maxDelay;

  /// Number of attempts after which an operation is marked failed.
  final int maxAttempts;

  /// Returns the delay before retry number [attempt], where the first retry is
  /// attempt 1.
  Duration delayForAttempt(int attempt) {
    if (attempt < 1 || attempt > maxAttempts) {
      throw InvalidOperationError('attempt must be between 1 and $maxAttempts');
    }
    final factor = pow(multiplier, attempt - 1).toDouble();
    final micros = factor.isFinite ? initialDelay.inMicroseconds * factor : double.infinity;
    if (!micros.isFinite || micros >= maxDelay.inMicroseconds) {
      return maxDelay;
    }
    return Duration(microseconds: micros.round());
  }
}

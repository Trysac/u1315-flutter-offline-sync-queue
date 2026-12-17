import 'sync_error.dart';

/// Source of the current instant used by the queue.
abstract interface class Clock {
  /// Returns the current instant. Implementations should return UTC values.
  DateTime now();
}

/// A [Clock] backed by the system clock.
final class SystemClock implements Clock {
  /// Creates a system clock.
  const SystemClock();

  @override
  DateTime now() => DateTime.now().toUtc();
}

/// A deterministic [Clock] for tests and examples.
final class ManualClock implements Clock {
  /// Creates a clock at [start], or at the Unix epoch when [start] is omitted.
  ManualClock([DateTime? start]) : _now = (start ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)).toUtc();

  DateTime _now;

  @override
  DateTime now() => _now;

  /// Moves the clock forward by [duration].
  ///
  /// Throws an [InvalidOperationError] when [duration] is negative.
  void advance(Duration duration) {
    if (duration.isNegative) {
      throw InvalidOperationError('duration must not be negative');
    }
    _now = _now.add(duration);
  }
}

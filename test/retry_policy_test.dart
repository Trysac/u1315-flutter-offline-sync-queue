import 'package:test/test.dart';
import 'package:trysac_flutter_offline_sync_queue/trysac_flutter_offline_sync_queue.dart';

void main() {
  group('RetryPolicy', () {
    test('uses exponential backoff from the initial delay', () {
      final policy = RetryPolicy(
        initialDelay: const Duration(seconds: 1),
        multiplier: 2,
        maxDelay: const Duration(seconds: 10),
      );
      expect(policy.delayForAttempt(1), const Duration(seconds: 1));
      expect(policy.delayForAttempt(2), const Duration(seconds: 2));
      expect(policy.delayForAttempt(3), const Duration(seconds: 4));
    });

    test('uses the multiplier for each attempt', () {
      final policy = RetryPolicy(
        initialDelay: const Duration(milliseconds: 100),
        multiplier: 3,
        maxDelay: const Duration(seconds: 10),
        maxAttempts: 4,
      );
      expect(policy.delayForAttempt(1), const Duration(milliseconds: 100));
      expect(policy.delayForAttempt(2), const Duration(milliseconds: 300));
      expect(policy.delayForAttempt(3), const Duration(milliseconds: 900));
    });

    test('caps a delay at maxDelay', () {
      final policy = RetryPolicy(
        initialDelay: const Duration(seconds: 1),
        multiplier: 2,
        maxDelay: const Duration(seconds: 10),
        maxAttempts: 10,
      );
      expect(policy.delayForAttempt(4), const Duration(seconds: 8));
      expect(policy.delayForAttempt(5), const Duration(seconds: 10));
    });

    test('handles huge attempts without overflow', () {
      final policy = RetryPolicy(
        initialDelay: const Duration(milliseconds: 1),
        multiplier: 10,
        maxDelay: const Duration(seconds: 1),
        maxAttempts: 100,
      );
      expect(policy.delayForAttempt(100), const Duration(seconds: 1));
    });

    test('allows a zero initial delay', () {
      final policy = RetryPolicy(initialDelay: Duration.zero, maxDelay: const Duration(seconds: 1));
      expect(policy.delayForAttempt(1), Duration.zero);
    });

    test('rejects an out-of-range attempt', () {
      final policy = RetryPolicy(maxAttempts: 3);
      expect(() => policy.delayForAttempt(0), throwsA(isA<InvalidOperationError>()));
      expect(() => policy.delayForAttempt(4), throwsA(isA<InvalidOperationError>()));
    });

    test('rejects invalid configuration', () {
      expect(() => RetryPolicy(initialDelay: const Duration(seconds: -1)), throwsA(isA<InvalidOperationError>()));
      expect(() => RetryPolicy(initialDelay: const Duration(hours: 2)), throwsA(isA<InvalidOperationError>()));
      expect(() => RetryPolicy(multiplier: 0.5), throwsA(isA<InvalidOperationError>()));
      expect(() => RetryPolicy(multiplier: 11), throwsA(isA<InvalidOperationError>()));
      expect(
        () => RetryPolicy(initialDelay: const Duration(seconds: 10), maxDelay: const Duration(seconds: 1)),
        throwsA(isA<InvalidOperationError>()),
      );
      expect(() => RetryPolicy(maxDelay: const Duration(days: 2)), throwsA(isA<InvalidOperationError>()));
      expect(() => RetryPolicy(maxAttempts: 0), throwsA(isA<InvalidOperationError>()));
      expect(() => RetryPolicy(maxAttempts: maxRetryAttempts + 1), throwsA(isA<InvalidOperationError>()));
    });
  });
}

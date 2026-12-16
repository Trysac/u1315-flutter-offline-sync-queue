import 'package:test/test.dart';
import 'package:trysac_flutter_offline_sync_queue/trysac_flutter_offline_sync_queue.dart';

void main() {
  group('ManualClock', () {
    test('starts at the Unix epoch in UTC by default', () {
      final clock = ManualClock();
      expect(clock.now(), DateTime.fromMillisecondsSinceEpoch(0, isUtc: true));
      expect(clock.now().isUtc, isTrue);
    });

    test('advances by a duration', () {
      final start = DateTime.utc(2024, 1, 1);
      final clock = ManualClock(start);
      clock.advance(const Duration(seconds: 5));
      expect(clock.now(), start.add(const Duration(seconds: 5)));
      expect(clock.now().isUtc, isTrue);
    });

    test('rejects a negative duration', () {
      final clock = ManualClock();
      expect(() => clock.advance(const Duration(seconds: -1)), throwsA(isA<InvalidOperationError>()));
    });

    test('normalizes the start instant to UTC', () {
      final local = DateTime(2024, 1, 1, 12);
      final clock = ManualClock(local);
      expect(clock.now(), local.toUtc());
      expect(clock.now().isUtc, isTrue);
    });
  });

  test('SystemClock returns a UTC instant', () {
    expect(const SystemClock().now().isUtc, isTrue);
  });
}

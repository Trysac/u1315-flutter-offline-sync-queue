import 'package:test/test.dart';
import 'package:trysac_flutter_offline_sync_queue/trysac_flutter_offline_sync_queue.dart';

final DateTime _now = DateTime.utc(2024, 1, 1);

SyncOperation _operation({String id = 'op-1', Map<String, Object?>? payload, int attempts = 0}) {
  return SyncOperation(
    id: id,
    operationType: 'notes.create',
    payload: payload ?? <String, Object?>{'title': 'Offline note'},
    createdAt: _now,
    attempts: attempts,
  );
}

Map<Object?, Object?> _validJson() => <Object?, Object?>{
  'id': 'op-1',
  'operationType': 'notes.create',
  'payload': <Object?, Object?>{'title': 'Offline note'},
  'createdAt': '2024-01-01T00:00:00.000Z',
  'attempts': 0,
  'nextAttemptAt': null,
  'lastErrorCode': null,
  'status': 'pending',
};

void main() {
  group('SyncOperation', () {
    test('creates an immutable operation with a frozen payload', () {
      final payload = <String, Object?>{'title': 'Offline note'};
      final operation = _operation(payload: payload);
      payload['title'] = 'changed';
      expect(operation.payload, <String, Object?>{'title': 'Offline note'});
      expect(() => operation.payload['title'] = 'changed', throwsUnsupportedError);
    });

    test('defaults createdAt to a UTC instant', () {
      final operation = SyncOperation(id: 'op-1', operationType: 'notes.create', payload: <String, Object?>{});
      expect(operation.createdAt.isUtc, isTrue);
    });

    test('rejects invalid identifiers and types', () {
      expect(
        () => SyncOperation(id: '', operationType: 'notes.create', payload: <String, Object?>{}, createdAt: _now),
        throwsA(isA<InvalidOperationError>()),
      );
      expect(
        () => SyncOperation(id: '../op', operationType: 'notes.create', payload: <String, Object?>{}, createdAt: _now),
        throwsA(isA<InvalidOperationError>()),
      );
      expect(
        () => SyncOperation(
          id: 'a' * (maxOperationIdLength + 1),
          operationType: 'notes.create',
          payload: <String, Object?>{},
          createdAt: _now,
        ),
        throwsA(isA<InvalidOperationError>()),
      );
      expect(
        () => SyncOperation(id: 'op-1', operationType: 'bad type', payload: <String, Object?>{}, createdAt: _now),
        throwsA(isA<InvalidOperationError>()),
      );
    });

    test('rejects invalid attempt and error-code values', () {
      expect(() => _operation(attempts: -1), throwsA(isA<InvalidOperationError>()));
      expect(() => _operation(attempts: maxRetryAttempts + 1), throwsA(isA<InvalidOperationError>()));
      expect(
        () => SyncOperation(
          id: 'op-1',
          operationType: 'notes.create',
          payload: <String, Object?>{},
          createdAt: _now,
          lastErrorCode: 'Bad Code',
        ),
        throwsA(isA<InvalidOperationError>()),
      );
    });

    test('rejects a failed operation with a next attempt time', () {
      expect(
        () => SyncOperation(
          id: 'op-1',
          operationType: 'notes.create',
          payload: <String, Object?>{},
          createdAt: _now,
          status: SyncOperationStatus.failed,
          nextAttemptAt: _now,
        ),
        throwsA(isA<InvalidOperationError>()),
      );
    });

    test('enforces payload size limits', () {
      final largePayload = <String, Object?>{'items': List<String>.generate(80, (_) => 'x' * 1000)};
      expect(() => _operation(payload: largePayload), throwsA(isA<PayloadTooLargeError>()));
    });

    test('enforces JSON depth and string-length limits', () {
      Object? nested = 'value';
      for (var index = 0; index < maxJsonDepth + 2; index++) {
        nested = <String, Object?>{'nested': nested};
      }
      expect(() => _operation(payload: <String, Object?>{'root': nested}), throwsA(isA<InvalidOperationError>()));
      expect(
        () => _operation(payload: <String, Object?>{'text': 'x' * (maxJsonStringLength + 1)}),
        throwsA(isA<InvalidOperationError>()),
      );
    });

    test('rejects cycles, unsupported values and non-finite numbers', () {
      final cyclic = <Object?>[];
      cyclic.add(cyclic);
      expect(() => _operation(payload: <String, Object?>{'cycle': cyclic}), throwsA(isA<InvalidOperationError>()));
      expect(
        () => _operation(payload: <String, Object?>{'when': DateTime.utc(2024)}),
        throwsA(isA<InvalidOperationError>()),
      );
      expect(() => _operation(payload: <String, Object?>{'number': double.nan}), throwsA(isA<InvalidOperationError>()));
    });

    test('round-trips through JSON', () {
      final operation = _operation();
      final restored = SyncOperation.fromJson(operation.toJson());
      expect(restored.id, operation.id);
      expect(restored.operationType, operation.operationType);
      expect(restored.payload, operation.payload);
      expect(restored.createdAt, operation.createdAt);
      expect(restored.attempts, operation.attempts);
      expect(restored.status, operation.status);
    });

    test('rejects invalid serialized operations', () {
      expect(() => SyncOperation.fromJson(null), throwsA(isA<InvalidOperationError>()));
      expect(() => SyncOperation.fromJson(<Object?, Object?>{}), throwsA(isA<InvalidOperationError>()));

      final badPayload = _validJson();
      badPayload['payload'] = 'not a map';
      expect(() => SyncOperation.fromJson(badPayload), throwsA(isA<InvalidOperationError>()));

      final badKey = _validJson();
      badKey['payload'] = <Object?, Object?>{1: 'value'};
      expect(() => SyncOperation.fromJson(badKey), throwsA(isA<InvalidOperationError>()));

      final badCreatedAt = _validJson();
      badCreatedAt['createdAt'] = 'not-a-date';
      expect(() => SyncOperation.fromJson(badCreatedAt), throwsA(isA<InvalidOperationError>()));

      final badAttempts = _validJson();
      badAttempts['attempts'] = '1';
      expect(() => SyncOperation.fromJson(badAttempts), throwsA(isA<InvalidOperationError>()));

      final badNext = _validJson();
      badNext['nextAttemptAt'] = 1;
      expect(() => SyncOperation.fromJson(badNext), throwsA(isA<InvalidOperationError>()));

      final badErrorCode = _validJson();
      badErrorCode['lastErrorCode'] = 1;
      expect(() => SyncOperation.fromJson(badErrorCode), throwsA(isA<InvalidOperationError>()));

      final badStatus = _validJson();
      badStatus['status'] = 'unknown';
      expect(() => SyncOperation.fromJson(badStatus), throwsA(isA<InvalidOperationError>()));

      final failedWithNext = _validJson();
      failedWithNext['status'] = 'failed';
      failedWithNext['nextAttemptAt'] = '2024-01-01T00:00:00.000Z';
      expect(() => SyncOperation.fromJson(failedWithNext), throwsA(isA<InvalidOperationError>()));
    });

    test('reports due and non-due operations', () {
      final operation = _operation();
      expect(operation.isDue(_now), isTrue);
      final delayed = operation.scheduledRetry(
        now: _now,
        policy: RetryPolicy(
          initialDelay: const Duration(seconds: 1),
          maxDelay: const Duration(seconds: 10),
          maxAttempts: 3,
        ),
        errorCode: 'executor-error',
      );
      expect(delayed.isDue(_now), isFalse);
      expect(delayed.isDue(_now.add(const Duration(seconds: 1))), isTrue);
      final failed = delayed.scheduledRetry(
        now: _now.add(const Duration(seconds: 1)),
        policy: RetryPolicy(
          initialDelay: const Duration(seconds: 1),
          maxDelay: const Duration(seconds: 10),
          maxAttempts: 2,
        ),
        errorCode: 'executor-error',
      );
      expect(failed.status, SyncOperationStatus.failed);
      expect(failed.isDue(_now.add(const Duration(days: 1))), isFalse);
    });

    test('schedules exponential backoff and stops at maxAttempts', () {
      final policy = RetryPolicy(
        initialDelay: const Duration(seconds: 1),
        multiplier: 2,
        maxDelay: const Duration(seconds: 10),
        maxAttempts: 3,
      );
      final operation = _operation();
      final first = operation.scheduledRetry(now: _now, policy: policy, errorCode: 'executor-error');
      expect(first.attempts, 1);
      expect(first.status, SyncOperationStatus.pending);
      expect(first.nextAttemptAt, _now.add(const Duration(seconds: 1)));
      expect(first.lastErrorCode, 'executor-error');

      final second = first.scheduledRetry(
        now: _now.add(const Duration(seconds: 1)),
        policy: policy,
        errorCode: 'executor-error',
      );
      expect(second.attempts, 2);
      expect(second.nextAttemptAt, _now.add(const Duration(seconds: 3)));

      final third = second.scheduledRetry(
        now: _now.add(const Duration(seconds: 3)),
        policy: policy,
        errorCode: 'executor-error',
      );
      expect(third.attempts, 3);
      expect(third.status, SyncOperationStatus.failed);
      expect(third.nextAttemptAt, isNull);
    });

    test('rejects an invalid error code when scheduling', () {
      final policy = RetryPolicy();
      expect(
        () => _operation().scheduledRetry(now: _now, policy: policy, errorCode: 'Bad'),
        throwsA(isA<InvalidOperationError>()),
      );
    });

    test('retries with a resolved payload', () {
      final policy = RetryPolicy(
        initialDelay: const Duration(seconds: 1),
        maxDelay: const Duration(seconds: 10),
        maxAttempts: 3,
      );
      final merged = _operation().retryWithPayload(
        payload: <String, Object?>{'title': 'Merged'},
        now: _now,
        policy: policy,
        errorCode: 'conflict',
      );
      expect(merged.payload, <String, Object?>{'title': 'Merged'});
      expect(merged.attempts, 1);
      expect(merged.status, SyncOperationStatus.pending);

      final exhausted = _operation(attempts: 2).retryWithPayload(
        payload: <String, Object?>{'title': 'Merged'},
        now: _now,
        policy: policy,
        errorCode: 'conflict',
      );
      expect(exhausted.attempts, 3);
      expect(exhausted.status, SyncOperationStatus.failed);

      final tooLarge = <String, Object?>{'items': List<String>.generate(80, (_) => 'x' * 1000)};
      expect(
        () => _operation().retryWithPayload(payload: tooLarge, now: _now, policy: policy, errorCode: 'conflict'),
        throwsA(isA<PayloadTooLargeError>()),
      );
    });

    test('does not leak the payload through toString', () {
      final operation = _operation(payload: <String, Object?>{'secret': 'do-not-print'});
      expect(operation.toString(), isNot(contains('do-not-print')));
    });
  });
}
